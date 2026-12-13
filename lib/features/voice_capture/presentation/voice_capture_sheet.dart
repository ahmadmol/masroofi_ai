import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/route_names.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_colors.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_shadows.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../data/voice_analysis_service.dart';
import 'voice_candidate_tile.dart';
import 'voice_session_controller.dart';

bool _sheetOpen = false;

/// يفتح بطاقة الإدخال الصوتي الزجاجية العائمة ويبدأ الاستماع فوراً.
/// [startWithText] يفتحها في وضع الكتابة بدل الميكروفون.
Future<void> showVoiceCaptureSheet(
  BuildContext context, {
  bool startWithText = false,
}) async {
  if (_sheetOpen) return;
  _sheetOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      barrierLabel: 'إغلاق',
      barrierColor: Colors.transparent,
      transitionDuration: AppMotion.of(context, AppMotion.sheet),
      pageBuilder: (ctx, _, _) => _VoiceOverlay(startWithText: startWithText),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = anim.drive(CurveTween(curve: AppMotion.curveEnter));
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  } finally {
    _sheetOpen = false;
  }
}

class _VoiceOverlay extends ConsumerStatefulWidget {
  const _VoiceOverlay({required this.startWithText});
  final bool startWithText;

  @override
  ConsumerState<_VoiceOverlay> createState() => _VoiceOverlayState();
}

class _VoiceOverlayState extends ConsumerState<_VoiceOverlay> {
  late bool _typing = widget.startWithText;
  final _text = TextEditingController();
  Timer? _autoClose;

  @override
  void initState() {
    super.initState();
    if (!_typing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(voiceSessionProvider.notifier).start();
      });
    }
  }

  @override
  void dispose() {
    _autoClose?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    if (ref.read(voiceSessionProvider).phase == VoicePhase.saving) return;
    await ref.read(voiceSessionProvider.notifier).cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceSessionProvider);
    ref.listen(voiceSessionProvider.select((s) => s.phase), (prev, next) {
      if (next == VoicePhase.saved) {
        HapticFeedback.mediumImpact();
        _autoClose = Timer(const Duration(milliseconds: 1600), () {
          if (mounted) Navigator.of(context).pop();
        });
      } else if (next == VoicePhase.review) {
        HapticFeedback.lightImpact();
      } else if (next == VoicePhase.error) {
        HapticFeedback.heavyImpact();
      }
    });

    final media = MediaQuery.of(context);
    final expanded =
        state.phase == VoicePhase.review || state.phase == VoicePhase.saving;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: state.phase == VoicePhase.listening ? null : _close,
              child: ColoredBox(color: Theme.of(context).colorScheme.scrim),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                media.padding.top + 24,
                12,
                media.viewInsets.bottom + media.padding.bottom + 12,
              ),
              child: AnimatedSize(
                duration: AppMotion.of(context, AppMotion.normal),
                curve: AppMotion.curveEnter,
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 520,
                    maxHeight: media.size.height * (expanded ? 0.86 : 0.8),
                  ),
                  child: Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.br28,
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: expanded
                        ? _phaseView(context, state)
                        : SingleChildScrollView(
                            child: _typing && state.phase == VoicePhase.idle
                                ? _typingView(context)
                                : _phaseView(context, state),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String title, {Widget? badge}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ?badge,
          IconButton(
            tooltip: 'إغلاق',
            onPressed: _close,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _phaseView(BuildContext context, VoiceSessionState s) {
    return switch (s.phase) {
      VoicePhase.idle ||
      VoicePhase.preparing => _listening(context, s, preparing: true),
      VoicePhase.listening => _listening(context, s),
      VoicePhase.processing => _processing(context, s),
      VoicePhase.review || VoicePhase.saving => _review(context, s),
      VoicePhase.saved => _saved(context, s),
      VoicePhase.error => _error(context, s),
    };
  }

  // ───────────────────────────── الاستماع ─────────────────────────────

  Widget _listening(
    BuildContext context,
    VoiceSessionState s, {
    bool preparing = false,
  }) {
    final theme = Theme.of(context);
    final f = context.finance;
    final secs = s.elapsed.inSeconds;
    final live = s.mode == CaptureMode.liveText;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(
          context,
          preparing ? 'لحظة…' : 'أسمعك الآن',
          badge: preparing
              ? null
              : AppStatusBadge(
                  label: live ? 'تعرّف مباشر' : 'ذكاء اصطناعي',
                  tone: live ? BadgeTone.brand : BadgeTone.gold,
                  icon: live ? Icons.graphic_eq_rounded : Icons.auto_awesome,
                  dense: true,
                ),
        ),
        const SizedBox(height: 8),
        _Orb(level: s.level, active: !preparing),
        const SizedBox(height: 14),
        SizedBox(
          height: 36,
          child: _Waveform(
            levels: AppMotion.reduced(context) || preparing
                ? const []
                : s.levels,
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${(secs ~/ 60)}:${(secs % 60).toString().padLeft(2, '0')}',
          style: theme.textTheme.labelLarge?.copyWith(
            color: f.textMuted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
          child: AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.fast),
            child: Text(
              s.liveText.isNotEmpty
                  ? s.liveText
                  : 'قل مثلاً: «دفعت تكسي عشرين ألف وأكلت شاورما بعشرة»',
              key: ValueKey(s.liveText.isEmpty),
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: s.liveText.isNotEmpty
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyMedium?.copyWith(color: f.textMuted),
            ),
          ),
        ),
        Text(
          live
              ? 'قل «خلص» أو اضغط إيقاف عند الانتهاء'
              : 'يتوقف تلقائياً عند سكوتك أو اضغط إيقاف',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Row(
            children: [
              _RoundAction(
                icon: Icons.keyboard_rounded,
                label: 'اكتب',
                onTap: () async {
                  await ref.read(voiceSessionProvider.notifier).cancel();
                  setState(() => _typing = true);
                },
              ),
              const Spacer(),
              _StopButton(
                enabled: !preparing,
                onTap: () => ref.read(voiceSessionProvider.notifier).stop(),
              ),
              const Spacer(),
              _RoundAction(
                icon: Icons.close_rounded,
                label: 'إلغاء',
                onTap: _close,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── المعالجة ─────────────────────────────

  Widget _processing(BuildContext context, VoiceSessionState s) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _header(context, 'أفهم كلامك…'),
        const SizedBox(height: 12),
        const _ThinkingOrb(),
        const SizedBox(height: 16),
        if (s.transcript.isNotEmpty || s.liveText.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              '«${s.transcript.isNotEmpty ? s.transcript : s.liveText}»',
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        const SizedBox(height: 6),
        Text(
          s.mode == CaptureMode.aiAudio
              ? 'أستخرج المبالغ والتصنيفات بالذكاء الاصطناعي'
              : 'أحلل الجملة وأستخرج العمليات',
          style: theme.textTheme.labelSmall,
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  // ───────────────────────────── المراجعة ─────────────────────────────

  Widget _review(BuildContext context, VoiceSessionState s) {
    final theme = Theme.of(context);
    final f = context.finance;
    final ledger = ref.watch(ledgerReadModelProvider).asData?.value;
    final accounts = ledger?.activeAccounts ?? const [];
    final categories =
        ledger?.categories.values.where((c) => !c.archived).toList() ??
        const [];
    final controller = ref.read(voiceSessionProvider.notifier);
    final totals = <String, int>{};
    for (final candidate in s.included) {
      final amount = candidate.amountNewSypQirsh;
      if (amount == null || candidate.transactionType == null) continue;
      final currency = candidate.enteredCurrencyEra.currencyCode;
      totals[currency] = (totals[currency] ?? 0) + amount;
    }
    final n = s.included.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(
          context,
          n == 1 ? 'راجع العملية' : 'راجع $n عمليات',
          badge: s.source == null
              ? null
              : AppStatusBadge(
                  label: s.source!.label,
                  tone: s.source == AnalysisSource.ai
                      ? BadgeTone.gold
                      : BadgeTone.brand,
                  icon: s.source == AnalysisSource.ai
                      ? Icons.auto_awesome
                      : Icons.offline_bolt_outlined,
                  dense: true,
                ),
        ),
        if (s.transcript.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Text(
              '«${s.transcript}»',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        if (s.notice != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: f.warningSoft,
                borderRadius: AppRadius.br12,
              ),
              child: Text(s.notice!, style: theme.textTheme.bodySmall),
            ),
          ),
        Flexible(
          child: ListView.separated(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: s.candidates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final c = s.candidates[i];
              return FadeSlideIn(
                index: i,
                child: VoiceCandidateTile(
                  key: ValueKey(c.candidateId),
                  candidate: c,
                  accounts: accounts,
                  categories: categories,
                  onChanged: controller.updateCandidate,
                  onRemove: () => controller.removeCandidate(c.candidateId),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (n > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Text('المجموع', style: theme.textTheme.labelLarge),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          totals.entries
                              .map(
                                (entry) => MoneyFormatter.format(
                                  amount: MoneyAmount.fromQirsh(entry.value),
                                  era: CurrencyEra.forCurrency(entry.key),
                                  abbreviateCurrency: true,
                                ),
                              )
                              .join(' · '),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!s.canConfirm && s.included.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'أكمل الحقول المعلّمة باللون البرتقالي قبل الحفظ',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: f.warning,
                    ),
                  ),
                ),
              Row(
                children: [
                  IconButton.outlined(
                    tooltip: 'سجّل من جديد',
                    onPressed: s.phase == VoicePhase.saving
                        ? null
                        : () => controller.start(),
                    icon: const Icon(Icons.mic_rounded),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.filled(
                      onPressed: s.canConfirm ? controller.confirm : null,
                      isLoading: s.phase == VoicePhase.saving,
                      isFullWidth: true,
                      icon: const Icon(Icons.check_rounded, size: 20),
                      label: n <= 1 ? 'تأكيد وحفظ' : 'حفظ الكل ($n)',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── تم الحفظ ─────────────────────────────

  Widget _saved(BuildContext context, VoiceSessionState s) {
    final theme = Theme.of(context);
    final f = context.finance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.4, end: 1),
            duration: AppMotion.of(context, AppMotion.slow),
            curve: Curves.elasticOut,
            builder: (context, v, child) =>
                Transform.scale(scale: v, child: child),
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: f.brandGradient,
                shape: BoxShape.circle,
                boxShadow: AppShadows.glow(AppColors.brand),
              ),
              child: const Icon(
                Icons.check_rounded,
                color: Colors.white,
                size: 40,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.savedCount == 1 ? 'تم الحفظ' : 'تم حفظ ${s.savedCount} عمليات',
            style: theme.textTheme.titleLarge,
          ),
          if (s.savedExpenseQirsh > 0)
            Text(
              'مصروف ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(s.savedExpenseQirsh), abbreviateCurrency: true)}',
              style: theme.textTheme.bodyMedium?.copyWith(color: f.textMuted),
            ),
        ],
      ),
    );
  }

  // ───────────────────────────── الخطأ ─────────────────────────────

  Widget _error(BuildContext context, VoiceSessionState s) {
    final theme = Theme.of(context);
    final f = context.finance;
    final controller = ref.read(voiceSessionProvider.notifier);
    final needsKey = (s.error ?? '').contains('مفتاح');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'لم يكتمل'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIconTile(
                icon: Icons.mic_off_rounded,
                color: f.warning,
                background: f.warningSoft,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(s.error ?? '', style: theme.textTheme.bodyMedium),
              ),
            ],
          ),
        ),
        if (s.transcript.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            child: Text('«${s.transcript}»', style: theme.textTheme.bodySmall),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (s.canRetry)
                AppButton.filled(
                  onPressed: controller.retry,
                  isFullWidth: true,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  label: 'حاول مرة أخرى',
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppButton.tonal(
                      onPressed: () async {
                        await controller.cancel();
                        setState(() => _typing = true);
                      },
                      icon: const Icon(Icons.keyboard_rounded, size: 18),
                      label: 'اكتبها',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: needsKey
                        ? AppButton.outlined(
                            onPressed: () {
                              Navigator.of(context).pop();
                              GoRouter.of(context).push(RouteNames.settings);
                            },
                            label: 'الإعدادات',
                          )
                        : AppButton.outlined(
                            onPressed: () => controller.start(
                              forceMode: s.mode == CaptureMode.aiAudio
                                  ? CaptureMode.liveText
                                  : null,
                            ),
                            label: s.mode == CaptureMode.aiAudio
                                ? 'تعرّف بالهاتف'
                                : 'سجّل مجدداً',
                          ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────── الكتابة ─────────────────────────────

  Widget _typingView(BuildContext context) {
    final theme = Theme.of(context);
    void submit() {
      final t = _text.text.trim();
      if (t.isEmpty) return;
      FocusScope.of(context).unfocus();
      ref.read(voiceSessionProvider.notifier).analyzeTyped(t);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, 'اكتب كما تتكلم'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: TextField(
            controller: _text,
            autofocus: true,
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => submit(),
            decoration: const InputDecoration(
              hintText: 'مثلاً: اشتريت خبز بخمس تلاف وقبضت راتب مليون',
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
          child: Text(
            'تقدر تكتب أكثر من عملية بجملة وحدة. «قديمة» تعني قسمة المبلغ على 100.',
            style: theme.textTheme.labelSmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconButton.outlined(
                tooltip: 'تسجيل صوتي',
                onPressed: () {
                  setState(() => _typing = false);
                  ref.read(voiceSessionProvider.notifier).start();
                },
                icon: const Icon(Icons.mic_rounded),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, v, _) => AppButton.filled(
                    onPressed: v.text.trim().isEmpty ? null : submit,
                    isFullWidth: true,
                    icon: const Icon(Icons.auto_awesome, size: 18),
                    label: 'حلّل',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── عناصر بصرية ─────────────────────────────

/// كرة الميكروفون: تتمدد حلقاتها مع شدة الصوت.
class _Orb extends StatelessWidget {
  const _Orb({required this.level, required this.active});
  final double level;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final l = active && !reduced && level.isFinite
        ? level.clamp(0.0, 1.0)
        : 0.0;
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (var i = 1; i >= 0; i--)
            AnimatedContainer(
              duration: AppMotion.of(
                context,
                const Duration(milliseconds: 120),
              ),
              width: 112 + i * 18 + 18 * l,
              height: 112 + i * 18 + 18 * l,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.mint.withValues(alpha: 0.28 - i * 0.15),
                ),
              ),
            ),
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.mint,
            ),
            child: active || reduced
                ? Icon(
                    active ? Icons.mic_none_rounded : Icons.hourglass_top,
                    color: AppColors.onMint,
                    size: 38,
                  )
                : const Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.onMint,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ThinkingOrb extends StatefulWidget {
  const _ThinkingOrb();
  @override
  State<_ThinkingOrb> createState() => _ThinkingOrbState();
}

class _ThinkingOrbState extends State<_ThinkingOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context) || !TickerMode.valuesOf(context).enabled) {
      _c.reset();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return SizedBox(
          width: 96,
          height: 96,
          child: CustomPaint(
            painter: _ArcPainter(_c.value, f.gold, AppColors.brand),
            child: Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: f.brandGradient,
                ),
                child: const Icon(Icons.auto_awesome, color: Colors.white),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.t, this.gold, this.brand);
  final double t;
  final Color gold;
  final Color brand;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    p.color = brand.withValues(alpha: 0.15);
    canvas.drawArc(rect.deflate(4), 0, math.pi * 2, false, p);
    p.color = gold;
    canvas.drawArc(rect.deflate(4), t * math.pi * 2, math.pi * 0.7, false, p);
  }

  @override
  bool shouldRepaint(covariant _ArcPainter old) =>
      old.t != t || old.gold != gold || old.brand != brand;
}

class _Waveform extends StatelessWidget {
  const _Waveform({required this.levels, required this.color});
  final List<double> levels;
  final Color color;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: const Size(200, 36),
      painter: _WaveformPainter(levels, color),
    ),
  );
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter(this.levels, this.color);
  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 32;
    final step = size.width / bars;
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = math.min(3, step * 0.55);
    for (var bar = 0; bar < bars; bar++) {
      final index = levels.length - bars + bar;
      final level = index >= 0 && levels[index].isFinite
          ? levels[index].clamp(0.0, 1.0)
          : 0.0;
      final halfHeight = 1 + (size.height / 2 - 3) * math.pow(level, 1.6);
      final x = (bar + 0.5) * step;
      paint.color = color.withValues(alpha: 0.35 + 0.65 * level);
      canvas.drawLine(
        Offset(x, size.height / 2 - halfHeight),
        Offset(x, size.height / 2 + halfHeight),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.levels != levels;
}

class _StopButton extends StatelessWidget {
  const _StopButton({required this.onTap, this.enabled = true});
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    return Semantics(
      button: true,
      label: 'إيقاف التسجيل والتحليل',
      child: GestureDetector(
        onTap: enabled
            ? () {
                HapticFeedback.mediumImpact();
                onTap();
              }
            : null,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.4,
          duration: AppMotion.of(context, AppMotion.fast),
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(shape: BoxShape.circle, color: f.expense),
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onError,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          onPressed: onTap,
          icon: Icon(icon),
          style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
        ),
        const SizedBox(height: 2),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}
