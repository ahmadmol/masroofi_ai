import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/design_system/components/app_card.dart';
import '../savings_circles/presentation/savings_circles_controller.dart';
import 'cloud_archive.dart';
import 'cloud_backup.dart';
import 'cloud_session.dart';
import 'supabase_api.dart';

class CloudSettingsTile extends StatelessWidget {
  const CloudSettingsTile({super.key});
  @override
  Widget build(BuildContext context) => AppCard(
    padding: EdgeInsets.zero,
    child: ListTile(
      leading: Icon(
        Icons.cloud_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: const Text('الحساب والنسخ السحابي'),
      subtitle: const Text('نسخ مشفّرة اختيارية واستعادة عند تغيير جهازك'),
      trailing: const Icon(Icons.chevron_left_rounded),
      onTap: () => CloudScreen.show(context),
    ),
  );
}

class CloudScreen extends ConsumerStatefulWidget {
  const CloudScreen({super.key});
  static bool _open = false;
  static Future<void> show(BuildContext context) async {
    if (_open) return;
    _open = true;
    try {
      await Navigator.of(
        context,
        rootNavigator: true,
      ).push<void>(MaterialPageRoute(builder: (_) => const CloudScreen()));
    } finally {
      _open = false;
    }
  }

  static Future<void> checkLink(BuildContext context) async {
    if (!_open && await CloudSession.flag('pending') && context.mounted) {
      await show(context);
    }
  }

  @override
  ConsumerState<CloudScreen> createState() => _CloudScreenState();
}

class _CloudScreenState extends ConsumerState<CloudScreen>
    with WidgetsBindingObserver {
  final email = TextEditingController();
  final password = TextEditingController();
  CloudStatus? status;
  bool busy = false, signup = false, google = false, failed = false;
  String? message;
  List<RemoteCopy>? remote;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !busy) unawaited(checkLink());
  }

  Future<void> checkLink() async {
    if (await CloudSession.flag('pending') && mounted && !busy) await load();
  }

  Future<T> use<T>(Future<T> Function(CloudBackup) action) {
    final local = ref.read(cloudLocalProvider);
    return CloudSession.run((s) => action(CloudBackup(s, local)));
  }

  Future<void> load() async {
    await run(() async {
      if (!await CloudSession.flag('available')) {
        throw const CloudFailure(
          'هذه النسخة مخصّصة للاستخدام المحلي. لم يُضبط اتصال السحابة.',
        );
      }
      if (await CloudSession.flag('pending')) {
        await use((b) => b.session.callback());
        return 'تم التحقق من الرابط.';
      }
      return null;
    });
    // Provider discovery never blocks local navigation or password sign-in.
    if (mounted && status?.email == null && status != null) {
      try {
        final enabled = await CloudSession.googleEnabled();
        if (mounted) setState(() => google = enabled);
      } catch (_) {}
    }
  }

  Future<void> run(Future<String?> Function() action) async {
    if (busy || !mounted) return;
    setState(() {
      busy = true;
      message = null;
      failed = false;
    });
    try {
      message = await action();
    } catch (e) {
      failed = true;
      message = e is CloudFailure
          ? e.message
          : 'تعذّر إتمام العملية. تحقّق من حالة النسخ وحاول مجدداً.';
    } finally {
      if (mounted) {
        try {
          status = await use((b) => b.status());
        } catch (_) {
          failed = true;
          message ??= 'تعذّرت قراءة حالة الحساب. أعد المحاولة.';
        }
        if (mounted) setState(() => busy = false);
      }
    }
  }

  Future<bool> confirm(String title, String text, String action) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Text(text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<String?> authenticate(String flow) async {
    final address = email.text.trim();
    final secret = password.text;
    if (flow != 'password' &&
        flow != 'google' &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      throw const CloudFailure('أدخل بريداً إلكترونياً صالحاً.');
    }
    if (((flow == 'signup' || flow == 'password') && secret.length < 8) ||
        (flow == 'login' && secret.isEmpty)) {
      throw const CloudFailure(
        'أدخل كلمة المرور. للكلمة الجديدة استخدم 8 محارف على الأقل.',
      );
    }
    await use(
      (b) => switch (flow) {
        'login' => b.session.login(address, secret),
        'password' => b.session.changePassword(secret),
        _ => b.session.start(flow, email: address, password: secret),
      },
    );
    if (mounted) password.clear();
    signup = false;
    return switch (flow) {
      'login' => 'تم تسجيل الدخول. بيانات هذا الجهاز لم تتغيّر.',
      'password' => 'تم تحديث كلمة المرور.',
      'google' => 'أكمل تسجيل الدخول في المتصفّح.',
      _ => 'إذا كان البريد مؤهلاً ستصلك رسالة. افتح الرابط على هذا الجهاز.',
    };
  }

  Future<String?> enroll() async {
    final copies = await use((b) => b.copies());
    if (!mounted) return null;
    final first = copies.isEmpty;
    final generated = first ? randomCode(24) : null;
    final choice = await showDialog<(String, String?)>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RecoveryKeyDialog(generated: generated, copies: copies),
    );
    if (choice == null || !mounted) return null;
    await use((b) => b.enroll(choice.$1, first: first, verifyName: choice.$2));
    remote = copies;
    return first
        ? 'تم تجهيز المفتاح. اختر «نسخ الآن» لحفظ أول نسخة.'
        : 'تم التحقق من مفتاح الاستعادة.';
  }

  String format(DateTime date) =>
      DateFormat('yyyy/MM/dd  HH:mm', 'en').format(date.toLocal());

  Future<String?> upload() async {
    final copies = await use((b) => b.copies());
    final head = copies.firstOrNull;
    if (!await confirm(
          'نسخ بيانات الجهاز؟',
          'ستُرفع نسخة مشفّرة من السجل والجمعيات إلى حساب ${status?.email}. '
              '${head == null ? '' : 'أحدث نسخة محفوظة بتاريخ ${format(head.time)}. لا يتم دمج النسخ. '}'
              'ستبقى أحدث سبع نسخ بعد التحقّق من الرفع.',
          'نسخ الآن',
        ) ||
        !mounted) {
      return null;
    }
    await use((b) => b.backup(confirmedHead: head?.name));
    remote = null;
    return 'تم رفع النسخة والتحقّق منها.';
  }

  Future<String?> restore(RemoteCopy? copy) async {
    final data = await use((b) => b.preview(copy));
    if (!await confirm(
          copy == null
              ? 'التراجع عن الاستعادة؟'
              : 'استعادة نسخة ${format(copy.time)}؟',
          '${data.accounts} حسابات • ${data.transactions} حركات • ${data.circles.length} جمعيات\n\n'
              'سيُستبدل السجل والجمعيات على هذا الجهاز بالكامل دون دمج. ستُحفظ نقطة تراجع مشفّرة مكان السابقة ويتوقف النسخ التلقائي. تبقى إعدادات الجهاز كما هي.',
          'تأكيد الاستبدال',
        ) ||
        !mounted) {
      return null;
    }
    try {
      await use((b) => b.restore(data));
    } finally {
      if (mounted) ref.invalidate(savingsCirclesProvider);
    }
    return 'اكتملت الاستعادة. راجع بياناتك قبل نسخها مجدداً.';
  }

  Future<String?> logout() async {
    if (!await confirm(
          'تسجيل الخروج؟',
          'ستبقى بياناتك المالية على الجهاز. سيتوقف النسخ التلقائي ويُحذف مفتاح الاستعادة المحفوظ على هذا الجهاز. تأكّد أن لديك نسخة منه.',
          'خروج',
        ) ||
        !mounted) {
      return null;
    }
    final confirmed = await use((b) => b.session.logout());
    remote = null;
    if (mounted) {
      email.clear();
      password.clear();
    }
    return confirmed
        ? 'تم تسجيل الخروج.'
        : 'تم الخروج محلياً. لم يتأكد إلغاء الجلسة لدى الخادم.';
  }

  Future<String?> schedule(bool enable, bool unmetered) async {
    if (enable &&
        !status!.automatic &&
        !await confirm(
          'تفعيل النسخ التلقائي؟',
          'سيحاول Android نسخ التغييرات كل يوم عند توفر الشبكة المناسبة حتى لو كان التطبيق مغلقاً. قد يتأخر الموعد حسب البطارية والاتصال.',
          'تفعيل',
        )) {
      return null;
    }
    if (!mounted) return null;
    await use((b) => b.session.setSchedule(enable, unmetered));
    return enable ? 'حُفظت جدولة النسخ.' : 'توقف النسخ التلقائي.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = status;
    final signed = state?.email != null;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('الحساب والنسخ السحابي')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AppCard(
                    backgroundColor: theme.colorScheme.primaryContainer
                        .withValues(alpha: .45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          signed
                              ? Icons.verified_user_outlined
                              : Icons.cloud_outlined,
                          size: 32,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          state?.email ?? 'بياناتك محفوظة على جهازك',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          signed
                              ? 'يُنسخ السجل المالي والجمعيات بعد التشفير. لا تشمل النسخة التسجيلات أو إعدادات الجهاز أو مفاتيح الخدمات.'
                              : 'الحساب اختياري. يمكنك استخدام مصروفي دون اتصال. تسجيل الدخول وحده لا يرفع بياناتك ولا يستبدلها.',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null || state?.warning != null)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          [?message, ?state?.warning].join('\n'),
                          style: TextStyle(
                            color: failed || state?.warning != null
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  AbsorbPointer(
                    absorbing: busy,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (state == null && !busy)
                          OutlinedButton(
                            onPressed: load,
                            child: const Text('إعادة المحاولة'),
                          ),
                        if (state != null && (!signed || state.recovery))
                          ...authFields(state.recovery),
                        if (state != null && signed && !state.recovery)
                          ...controls(state),
                        if (signed)
                          TextButton.icon(
                            onPressed: () => run(logout),
                            icon: const Icon(Icons.logout),
                            label: const Text('تسجيل الخروج'),
                          )
                        else
                          TextButton(
                            onPressed: () => Navigator.maybePop(context),
                            child: const Text('متابعة الاستخدام المحلي'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> authFields(bool recovery) => [
    if (!recovery) ...[
      TextField(
        controller: email,
        textDirection: TextDirection.ltr,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        decoration: const InputDecoration(
          labelText: 'البريد الإلكتروني',
          prefixIcon: Icon(Icons.alternate_email),
        ),
      ),
      const SizedBox(height: 12),
    ],
    TextField(
      controller: password,
      textDirection: TextDirection.ltr,
      obscureText: true,
      enableSuggestions: false,
      autocorrect: false,
      autofillHints: [
        signup || recovery ? AutofillHints.newPassword : AutofillHints.password,
      ],
      decoration: InputDecoration(
        labelText: recovery ? 'كلمة مرور جديدة' : 'كلمة المرور',
        prefixIcon: const Icon(Icons.lock_outline),
      ),
    ),
    const SizedBox(height: 16),
    FilledButton(
      onPressed: () => run(
        () => authenticate(
          recovery
              ? 'password'
              : signup
              ? 'signup'
              : 'login',
        ),
      ),
      child: Text(
        recovery
            ? 'حفظ كلمة المرور'
            : signup
            ? 'إنشاء الحساب'
            : 'تسجيل الدخول',
      ),
    ),
    if (!recovery) ...[
      if (google)
        OutlinedButton(
          onPressed: () => run(() => authenticate('google')),
          child: const Text('المتابعة باستخدام Google'),
        ),
      TextButton(
        onPressed: () => setState(() {
          signup = !signup;
          message = null;
        }),
        child: Text(signup ? 'لديّ حساب بالفعل' : 'إنشاء حساب جديد'),
      ),
      if (!signup)
        TextButton(
          onPressed: () => run(() => authenticate('recover')),
          child: const Text('نسيت كلمة المرور؟'),
        ),
    ],
  ];

  List<Widget> controls(CloudStatus state) => [
    if (!state.enrolled) ...[
      const Text(
        'احتفظ بمفتاح الاستعادة خارج الجهاز. لا يمكن استرداده من البريد أو من كلمة مرور الحساب.',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => run(enroll),
        icon: const Icon(Icons.key),
        label: const Text('إعداد النسخ أو استعادة نسخة'),
      ),
    ] else ...[
      Text(
        state.last == null
            ? 'لم تُرفع نسخة من هذه الجلسة بعد.'
            : 'آخر رفع موثّق من هنا  ${format(DateTime.parse(state.last!))}',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: () => run(upload),
        icon: const Icon(Icons.cloud_upload_outlined),
        label: const Text('نسخ الآن'),
      ),
      const SizedBox(height: 12),
      AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('نسخ يومي عند التغيير'),
              subtitle: Text(
                state.canSchedule
                    ? 'بحسب اتصال الجهاز والطاقة'
                    : 'أنشئ نسخة يدوية أولاً',
              ),
              value: state.automatic,
              onChanged: state.canSchedule
                  ? (v) => run(() => schedule(v, state.unmetered))
                  : null,
            ),
            if (state.automatic)
              SwitchListTile(
                title: const Text('الشبكات غير المحدودة فقط'),
                subtitle: const Text('مثل Wi-Fi غير المقنّن'),
                value: state.unmetered,
                onChanged: (v) => run(() => schedule(true, v)),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        icon: const Icon(Icons.history),
        label: const Text('عرض النسخ والاستعادة'),
        onPressed: () => run(() async {
          remote = await use((b) => b.copies());
          return remote!.isEmpty ? 'لا توجد نسخ بعد.' : null;
        }),
      ),
      for (final copy in remote ?? <RemoteCopy>[])
        ListTile(
          leading: const Icon(Icons.cloud_done_outlined),
          title: Text(format(copy.time)),
          subtitle: Text('${(copy.bytes / 1024).toStringAsFixed(1)} ك.ب'),
          trailing: const Icon(Icons.preview_outlined),
          onTap: () => run(() => restore(copy)),
        ),
      if (state.rollback)
        OutlinedButton.icon(
          onPressed: () => run(() => restore(null)),
          icon: const Icon(Icons.undo),
          label: const Text('معاينة نقطة التراجع المحلية'),
        ),
    ],
  ];
}

class _RecoveryKeyDialog extends StatefulWidget {
  const _RecoveryKeyDialog({this.generated, required this.copies});
  final List<RemoteCopy> copies;
  final String? generated;
  @override
  State<_RecoveryKeyDialog> createState() => _RecoveryKeyDialogState();
}

class _RecoveryKeyDialogState extends State<_RecoveryKeyDialog> {
  String value = '';
  late String? name = widget.copies.firstOrNull?.name;
  @override
  Widget build(BuildContext context) {
    final code = widget.generated;
    return AlertDialog(
      scrollable: true,
      title: Text(code == null ? 'مفتاح الاستعادة' : 'احفظ هذا المفتاح الآن'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (code != null) ...[
            const Text(
              'احفظ المفتاح في مدير كلمات مرور خارج الهاتف. فقدانه يعني فقدان إمكانية استعادة النسخ بعد الخروج. لن نعرضه مجدداً.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              code,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
          ] else
            const Text(
              'أدخل المفتاح الذي حفظته عند إعداد النسخ، وليس كلمة مرور الحساب.',
            ),
          if (widget.copies.length > 1)
            DropdownButtonFormField<String>(
              initialValue: name,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'نسخة التحقّق من المفتاح',
              ),
              items: [
                for (final item in widget.copies)
                  DropdownMenuItem(
                    value: item.name,
                    child: Text(
                      DateFormat(
                        'yyyy/MM/dd HH:mm:ss',
                        'en',
                      ).format(item.time.toLocal()),
                      textDirection: TextDirection.ltr,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => name = v),
            ),
          TextField(
            onChanged: (text) => setState(() => value = text.trim()),
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: code == null
                  ? 'مفتاح النسخة'
                  : 'أعد إدخال المفتاح للتأكيد',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: value.length == 32 && (code == null || value == code)
              ? () => Navigator.pop(context, (value, name))
              : null,
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}
