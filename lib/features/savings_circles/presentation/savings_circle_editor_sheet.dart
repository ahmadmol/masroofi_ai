import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/design_system/components/amount_text.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../accounts/presentation/money_hub_widgets.dart';
import '../domain/savings_circle.dart';
import 'savings_circles_controller.dart';

/// ورقة إنشاء أو تعديل جمعية.
class SavingsCircleEditorSheet extends ConsumerStatefulWidget {
  const SavingsCircleEditorSheet({super.key, this.initial});

  final SavingsCircle? initial;

  static Future<void> show(BuildContext context, {SavingsCircle? initial}) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SavingsCircleEditorSheet(initial: initial),
    );
  }

  @override
  ConsumerState<SavingsCircleEditorSheet> createState() =>
      _SavingsCircleEditorSheetState();
}

class _SavingsCircleEditorSheetState
    extends ConsumerState<SavingsCircleEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _share;
  late final TextEditingController _note;
  late int _members;
  late int _myTurn;
  late DateTime _startMonth;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    final now = DateTime.now();
    _name = TextEditingController(text: c?.name ?? '');
    _share = TextEditingController(
      text: c == null
          ? ''
          : MoneyFormatter.format(
              amount: MoneyAmount.fromQirsh(c.monthlyShareQirsh),
              includeCurrency: false,
            ).replaceAll(',', ''),
    );
    _note = TextEditingController(text: c?.note ?? '');
    _members = c?.membersCount ?? 10;
    _myTurn = c?.myTurnIndex ?? 1;
    _startMonth = c?.startMonth ?? DateTime(now.year, now.month);
  }

  @override
  void dispose() {
    _name.dispose();
    _share.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _shareQirsh =>
      MoneyParser.tryParseNewSyp(_share.text.trim())?.newSypQirsh;

  Future<void> _save() async {
    if (_saving) return;
    final share = _shareQirsh ?? 0;
    final error = SavingsCircle.validate(
      name: _name.text,
      monthlyShareQirsh: share,
      membersCount: _members,
      myTurnIndex: _myTurn,
    );
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final note = _note.text.trim();
    final initial = widget.initial;
    final circle = initial == null
        ? SavingsCircle(
            id: 'circle_${const Uuid().v4()}',
            name: _name.text.trim(),
            monthlyShareQirsh: share,
            membersCount: _members,
            myTurnIndex: _myTurn,
            startMonth: _startMonth,
            note: note.isEmpty ? null : note,
          )
        : initial.copyWith(
            name: _name.text.trim(),
            monthlyShareQirsh: share,
            membersCount: _members,
            myTurnIndex: _myTurn,
            startMonth: _startMonth,
            note: note.isEmpty ? null : note,
            clearNote: note.isEmpty,
          );
    try {
      await ref.read(savingsCirclesProvider.notifier).upsert(circle);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'تم تحديث الجمعية' : 'تمت إضافة «${circle.name}»',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = FailureMessages.forUser(
          e,
          fallback: 'تعذّر حفظ الجمعية. حاول مجدداً.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final share = _shareQirsh;
    final preview = SavingsCircle(
      id: 'preview',
      name: _name.text,
      monthlyShareQirsh: share ?? 0,
      membersCount: _members,
      myTurnIndex: _myTurn.clamp(1, _members),
      startMonth: _startMonth,
    );

    return HubSheetFrame(
      title: _isEditing ? 'تعديل الجمعية' : 'جمعية جديدة',
      subtitle: 'كل شهر قسط ثابت، وكل عضو بيقبض المبلغ كامل بدوره',
      icon: Icons.groups_rounded,
      iconColor: f.gold,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: !_isEditing,
            decoration: InputDecoration(
              labelText: 'اسم الجمعية',
              hintText: 'مثلاً: جمعية الشغل، جمعية الجيران…',
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.s16),
          TextField(
            controller: _share,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'القسط الشهري',
              suffixText: 'ل.س',
              hintText: '0.00',
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: [
              Expanded(
                child: _Stepper(
                  label: 'عدد الأعضاء',
                  value: _members,
                  min: SavingsCircle.minMembers,
                  max: SavingsCircle.maxMembers,
                  onChanged: (v) => setState(() {
                    _members = v;
                    if (_myTurn > v) _myTurn = v;
                  }),
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: _Stepper(
                  label: 'دوري بالقبض',
                  value: _myTurn,
                  min: 1,
                  max: _members,
                  onChanged: (v) => setState(() => _myTurn = v),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s16),
          const HubFieldLabel('أول شهر بالجمعية'),
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadius.brPill,
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'الشهر السابق',
                  onPressed: () => setState(
                    () => _startMonth = DateTime(
                      _startMonth.year,
                      _startMonth.month - 1,
                    ),
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Text(
                    syrianMonthLabel(_startMonth),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'الشهر التالي',
                  onPressed: () => setState(
                    () => _startMonth = DateTime(
                      _startMonth.year,
                      _startMonth.month + 1,
                    ),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          // معاينة حية
          Container(
            padding: const EdgeInsets.all(AppSpacing.s12),
            decoration: BoxDecoration(
              color: f.goldSoft,
              borderRadius: AppRadius.br16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.savings_rounded, size: 18, color: f.gold),
                    const SizedBox(width: AppSpacing.s8),
                    Text(
                      'رح تقبض: ',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: f.gold,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: AmountText(
                          amount: MoneyAmount.fromQirsh(preview.totalPotQirsh),
                          abbreviateCurrency: true,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: f.gold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'دورك: الشهر $_myTurn (${syrianMonthLabel(preview.myTurnMonth)}) · آخر شهر ${syrianMonthLabel(preview.lastMonth)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: f.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: 'ملاحظة (اختياري)',
              hintText: 'مين المسؤول عن الجمعية، يوم الدفع…',
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          if (_error != null) ...[
            Text(
              _error!,
              style: theme.textTheme.bodySmall?.copyWith(color: f.expense),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          AppButton.filled(
            isFullWidth: true,
            isLoading: _saving,
            label: _isEditing ? 'حفظ التعديلات' : 'إضافة الجمعية',
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HubFieldLabel(label),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: AppRadius.br12,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'إنقاص $label',
                onPressed: value > min ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Text(
                  '$value',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'زيادة $label',
                onPressed: value < max ? () => onChanged(value + 1) : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
