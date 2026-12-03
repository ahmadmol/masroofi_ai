import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/platform/home_entry_bridge.dart';
import '../../voice_capture/data/gemini_client.dart';
import '../../voice_capture/data/voice_analysis_service.dart';
import '../domain/app_settings.dart';
import 'settings_controller.dart';

/// قسم «الذكاء الاصطناعي والصوت» + «الوصول السريع من خارج التطبيق».
class AiVoiceSettingsSection extends ConsumerStatefulWidget {
  const AiVoiceSettingsSection({super.key, required this.settings});
  final AppSettings settings;

  @override
  ConsumerState<AiVoiceSettingsSection> createState() =>
      _AiVoiceSettingsSectionState();
}

class _AiVoiceSettingsSectionState
    extends ConsumerState<AiVoiceSettingsSection> {
  late final TextEditingController _key =
      TextEditingController(text: widget.settings.geminiApiKey ?? '');
  bool _obscure = true;
  bool _testing = false;
  String? _testResult;
  bool? _testOk;

  static const _models = [
    ('gemini-3.5-flash-lite', 'Flash-Lite 3.5 (موصى به، مجاني)'),
    ('gemini-3.1-flash-lite', 'Flash-Lite 3.1'),
    ('gemini-2.5-flash-lite', 'Flash-Lite 2.5'),
    ('gemini-3.6-flash', 'Flash 3.6 (أدق، حد يومي أقل)'),
  ];

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  SettingsController get _controller =>
      ref.read(settingsControllerProvider.notifier);

  Future<void> _saveKey() async {
    final value = _key.text.trim();
    await _controller.updateWith(
      (s) => value.isEmpty
          ? s.copyWith(clearGeminiApiKey: true)
          : s.copyWith(geminiApiKey: value),
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(value.isEmpty ? 'أُزيل المفتاح' : 'حُفظ المفتاح محلياً'),
        ),
      );
    }
  }

  Future<void> _test() async {
    final key = _key.text.trim();
    if (key.isEmpty) return;
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final result = await ref.read(geminiClientProvider).generateJson(
            apiKey: key,
            model: widget.settings.aiModel,
            systemInstruction:
                'استخرج الحركات المالية من النص. أرجع JSON فقط.',
            parts: const [AiTextPart('دفعت تكسي عشرين ألف')],
            schema: VoiceAnalysisService.responseSchema,
          );
      final items = (result['items'] as List?)?.length ?? 0;
      setState(() {
        _testOk = true;
        _testResult = 'يعمل ✓ — فهم $items عملية من جملة تجريبية.';
      });
      if (key != (widget.settings.geminiApiKey ?? '')) await _saveKey();
    } on AiFailure catch (e) {
      setState(() {
        _testOk = false;
        _testResult = e.message;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final s = widget.settings;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(
          title: 'الذكاء الاصطناعي والصوت',
          subtitle: 'قلب التطبيق: سجّل مصاريفك بصوتك',
          icon: Icons.auto_awesome,
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppStatusBadge(
                    label: s.hasAiKey ? 'Gemini مفعّل' : 'بدون مفتاح',
                    tone: s.hasAiKey ? BadgeTone.income : BadgeTone.warning,
                    icon: s.hasAiKey
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                  ),
                  const Spacer(),
                  Text('مجاني', style: theme.textTheme.labelSmall),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'مع مفتاح Gemini المجاني يُرسَل التسجيل الصوتي إلى Google ليُفرَّغ '
                'ويُحلَّل باللهجة السورية بدقة عالية. بدونه يعمل التعرف على الكلام '
                'في هاتفك مع المحلل المحلي.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _key,
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'مفتاح Gemini API',
                  hintText: 'AIza…',
                  prefixIcon: const Icon(Icons.key_rounded),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'لصق',
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: () async {
                          final data = await Clipboard.getData('text/plain');
                          if (data?.text != null) {
                            _key.text = data!.text!.trim();
                          }
                        },
                      ),
                      IconButton(
                        tooltip: _obscure ? 'إظهار' : 'إخفاء',
                        icon: Icon(_obscure
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppButton.filled(
                      onPressed: _testing ? null : _test,
                      isLoading: _testing,
                      label: 'اختبار وحفظ',
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppButton.outlined(onPressed: _saveKey, label: 'حفظ'),
                ],
              ),
              if (_testResult != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _testOk == true ? f.incomeSoft : f.expenseSoft,
                    borderRadius: AppRadius.br12,
                  ),
                  child: Text(_testResult!, style: theme.textTheme.bodySmall),
                ),
              ],
              const SizedBox(height: 12),
              _HowToGetKey(),
              const Divider(height: 28),
              DropdownButtonFormField<String>(
                initialValue: _models.any((m) => m.$1 == s.aiModel)
                    ? s.aiModel
                    : _models.first.$1,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'النموذج',
                  prefixIcon: Icon(Icons.memory_rounded),
                ),
                items: [
                  for (final (id, label) in _models)
                    DropdownMenuItem(value: id, child: Text(label)),
                ],
                onChanged: (v) {
                  if (v != null) _controller.updateWith((x) => x.copyWith(aiModel: v));
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<VoiceEngineMode>(
                initialValue: s.voiceEngine,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'طريقة التعرف على الصوت',
                  prefixIcon: Icon(Icons.graphic_eq_rounded),
                ),
                items: [
                  for (final m in VoiceEngineMode.values)
                    DropdownMenuItem(value: m, child: Text(m.displayName)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    _controller.updateWith((x) => x.copyWith(voiceEngine: v));
                  }
                },
              ),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('الإيقاف بكلمة «خلص»'),
                subtitle: const Text(
                  'في وضع التعرف المباشر: قل «خلص» أو «وقف» لإنهاء التسجيل',
                ),
                value: s.voiceStopWordEnabled,
                onChanged: (v) => _controller
                    .updateWith((x) => x.copyWith(voiceStopWordEnabled: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const AppSectionHeader(
          title: 'الوصول السريع من خارج التطبيق',
          subtitle: 'سجّل مصروف بدون ما تفتح التطبيق',
          icon: Icons.widgets_rounded,
        ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('أداة الشاشة الرئيسية والاختصارات'),
                subtitle: const Text(
                  'أداة «سجّل مصروف» + بلاطة في الإعدادات السريعة + اختصار عند الضغط المطوّل على الأيقونة',
                ),
                value: s.homeEntryPointsEnabled,
                onChanged: (v) => _controller
                    .updateWith((x) => x.copyWith(homeEntryPointsEnabled: v)),
              ),
              if (s.homeEntryPointsEnabled) ...[
                const SizedBox(height: 4),
                AppButton.tonal(
                  onPressed: () async {
                    final ok =
                        await ref.read(homeEntryBridgeProvider).requestPinWidget();
                    if (!context.mounted) return;
                    if (!ok) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'اضغط مطولاً على الشاشة الرئيسية ← الأدوات ← مصروفي',
                          ),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.add_to_home_screen_rounded, size: 20),
                  label: 'أضف الأداة إلى الشاشة الرئيسية',
                ),
                const SizedBox(height: 8),
                Text(
                  'لإضافة البلاطة: اسحب لوحة الإعدادات السريعة ← تعديل ← اسحب «مصروفي — صوت».',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _HowToGetKey extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    const url = 'https://aistudio.google.com/apikey';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: f.surfaceWarm,
        borderRadius: AppRadius.br16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('كيف أحصل على مفتاح مجاني؟', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Text(
            '1. افتح الرابط وسجّل دخولك بحساب Google.\n'
            '2. اضغط «Create API key» وانسخ المفتاح.\n'
            '3. الصقه هنا واضغط «اختبار وحفظ».\n'
            'المفتاح يُحفظ على هاتفك فقط ولا يُرسل إلا إلى Google.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () async {
              await Clipboard.setData(const ClipboardData(text: url));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('نُسخ الرابط — الصقه في المتصفح')),
                );
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.copy_rounded, size: 16, color: theme.colorScheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      url,
                      textDirection: TextDirection.ltr,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
