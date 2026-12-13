import 'package:flutter/material.dart';

import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../../accounts/domain/financial_account.dart';
import '../../accounts/presentation/account_editor_sheet.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_icons.dart';
import '../../transactions/domain/financial_transaction.dart';
import '../domain/extraction_candidate.dart';

/// بطاقة مراجعة مدمجة لحركة مستخرجة: كل حقل قابل للتعديل بلمسة.
class VoiceCandidateTile extends StatefulWidget {
  const VoiceCandidateTile({
    super.key,
    required this.candidate,
    required this.accounts,
    required this.categories,
    required this.onChanged,
    required this.onRemove,
  });

  final ExtractionCandidate candidate;
  final List<FinancialAccount> accounts;
  final List<Category> categories;
  final ValueChanged<ExtractionCandidate> onChanged;
  final VoidCallback onRemove;

  @override
  State<VoiceCandidateTile> createState() => _VoiceCandidateTileState();
}

class _VoiceCandidateTileState extends State<VoiceCandidateTile> {
  late final TextEditingController _amount;
  late final TextEditingController _note;

  ExtractionCandidate get c => widget.candidate;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: _amountText(c.amountNewSypQirsh));
    _note = TextEditingController(text: c.note ?? '');
  }

  @override
  void didUpdateWidget(covariant VoiceCandidateTile old) {
    super.didUpdateWidget(old);
    if (old.candidate.candidateId != c.candidateId) {
      _amount.text = _amountText(c.amountNewSypQirsh);
      _note.text = c.note ?? '';
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  static String _amountText(int? qirsh) {
    if (qirsh == null) return '';
    final m = MoneyAmount.fromQirsh(qirsh);
    return m.newSypQirshPart == 0
        ? '${m.newSypWhole}'
        : '${m.newSypWhole}.${m.newSypQirshPart.toString().padLeft(2, '0')}';
  }

  bool get _supported =>
      c.intent == TransactionIntent.expense ||
      c.intent == TransactionIntent.income ||
      c.intent == TransactionIntent.transfer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final type = c.transactionType ?? TransactionType.expense;
    final (Color tone, Color soft, IconData icon) = switch (type) {
      TransactionType.expense => (
        f.expense,
        f.expenseSoft,
        Icons.north_east_rounded,
      ),
      TransactionType.income => (
        f.income,
        f.incomeSoft,
        Icons.south_west_rounded,
      ),
      TransactionType.transfer => (
        f.transfer,
        f.transferSoft,
        Icons.swap_horiz_rounded,
      ),
    };

    if (!_supported) return _unsupported(context);

    final category = widget.categories
        .where((x) => x.id == c.categoryId)
        .firstOrNull;
    final account = widget.accounts
        .where((a) => a.id == c.accountId)
        .firstOrNull;
    final toAccount = widget.accounts
        .where((a) => a.id == c.toAccountId)
        .firstOrNull;
    final ready = c.canBeCommitted;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: AppRadius.br20,
        border: Border.all(
          color: ready
              ? theme.colorScheme.outlineVariant
              : f.warning.withValues(alpha: 0.6),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppIconTile(icon: icon, color: tone, background: soft, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w700,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'المبلغ',
                    suffixText: c.enteredCurrencyEra == CurrencyEra.usd
                        ? 'دولار'
                        : 'ل.س',
                    suffixStyle: theme.textTheme.labelMedium?.copyWith(
                      color: f.textMuted,
                    ),
                  ),
                  onChanged: (v) {
                    final era = CurrencyEra.forCurrency(
                      c.enteredCurrencyEra.currencyCode,
                    );
                    final parsed = MoneyParser.tryParseForCurrency(v, era);
                    final edited = c.copyWith(enteredCurrencyEra: era);
                    widget.onChanged(
                      parsed == null || parsed.newSypQirsh <= 0
                          ? _clearAmount(edited)
                          : edited.copyWith(
                              amountNewSypQirsh: parsed.newSypQirsh,
                            ),
                    );
                  },
                ),
              ),
              IconButton(
                tooltip: 'حذف',
                visualDensity: VisualDensity.compact,
                onPressed: widget.onRemove,
                icon: Icon(Icons.close_rounded, color: f.textFaint, size: 20),
              ),
            ],
          ),
          if (c.enteredCurrencyEra == CurrencyEra.oldEra &&
              c.amountNewSypQirsh != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 46, bottom: 4),
              child: Text(
                'قلتَ ${MoneyFormatter.format(amount: MoneyAmount.fromQirsh(c.amountNewSypQirsh!), era: CurrencyEra.oldEra)} ← حُوّلت للجديدة',
                style: theme.textTheme.labelSmall?.copyWith(color: f.gold),
              ),
            ),
          TextField(
            controller: _note,
            style: theme.textTheme.bodyMedium,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'وصف (اختياري)',
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onChanged: (v) => widget.onChanged(c.copyWith(note: v)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(
                context,
                label: type.displayName,
                icon: Icons.tune_rounded,
                color: tone,
                onTap: () => _pickType(context),
              ),
              if (type != TransactionType.transfer)
                _chip(
                  context,
                  label: category?.name ?? 'اختر تصنيفاً',
                  icon: category == null
                      ? Icons.help_outline_rounded
                      : CategoryIcons.getIcon(category.iconKey),
                  color: category == null
                      ? f.warning
                      : CategoryIcons.getColor(category.colorToken, theme),
                  onTap: () => _pickCategory(context, type),
                ),
              _chip(
                context,
                label: account?.name ?? 'اختر حساباً',
                icon: Icons.account_balance_wallet_outlined,
                color: account == null ? f.warning : theme.colorScheme.primary,
                onTap: () => _pickAccount(context, to: false),
              ),
              if (type == TransactionType.transfer)
                _chip(
                  context,
                  label: toAccount == null
                      ? 'إلى حساب…'
                      : 'إلى ${toAccount.name}',
                  icon: Icons.arrow_back_rounded,
                  color: toAccount == null ? f.warning : f.transfer,
                  onTap: () => _pickAccount(context, to: true),
                ),
              _chip(
                context,
                label: _dayLabel(c.occurredAtUtc.toLocal()),
                icon: Icons.event_rounded,
                color: f.textMuted,
                onTap: () => _pickDate(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  ExtractionCandidate _clearAmount(ExtractionCandidate x) =>
      ExtractionCandidate(
        candidateId: x.candidateId,
        captureId: x.captureId,
        rawFragment: x.rawFragment,
        normalizedText: x.normalizedText,
        intent: x.intent,
        transactionType: x.transactionType,
        amountNewSypQirsh: null,
        rawAmountText: x.rawAmountText,
        enteredCurrencyEra: x.enteredCurrencyEra,
        accountId: x.accountId,
        toAccountId: x.toAccountId,
        categoryId: x.categoryId,
        occurredAtUtc: x.occurredAtUtc,
        note: x.note,
        reviewStatus: x.reviewStatus,
        ambiguities: x.ambiguities,
      );

  Widget _unsupported(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final reason = c.ambiguities.contains(AmbiguityReason.debtUnsupported)
        ? 'هذه عملية دين/سلفة — سجّلها من «أموالي ← الديون».'
        : c.ambiguities.contains(AmbiguityReason.unsupportedCurrency)
        ? 'اختر الليرة السورية الجديدة أو الدولار الأمريكي.'
        : 'عبارة غير مالية.';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: f.warningSoft,
        borderRadius: AppRadius.br16,
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: f.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.rawFragment, style: theme.textTheme.titleSmall),
                Text(reason, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.onRemove,
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: AppRadius.brPill,
      child: InkWell(
        borderRadius: AppRadius.brPill,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: color),
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.expand_more_rounded, size: 15, color: color),
            ],
          ),
        ),
      ),
    );
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'مبارح';
    if (diff == 2) return 'أول مبارح';
    return '${d.day}/${d.month}';
  }

  Future<void> _pickType(BuildContext context) async {
    final picked = await _sheet<TransactionType>(context, 'نوع العملية', [
      for (final t in TransactionType.values)
        (
          t,
          t.displayName,
          switch (t) {
            TransactionType.expense => Icons.north_east_rounded,
            TransactionType.income => Icons.south_west_rounded,
            TransactionType.transfer => Icons.swap_horiz_rounded,
          },
        ),
    ]);
    if (picked == null || picked == c.transactionType) return;
    widget.onChanged(
      c.copyWith(
        transactionType: picked,
        intent: switch (picked) {
          TransactionType.expense => TransactionIntent.expense,
          TransactionType.income => TransactionIntent.income,
          TransactionType.transfer => TransactionIntent.transfer,
        },
        clearCategory: true,
        clearDestination: picked != TransactionType.transfer,
      ),
    );
  }

  Future<void> _pickCategory(BuildContext context, TransactionType type) async {
    final kind = type == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final options = widget.categories.where((x) => x.kind == kind).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    final picked = await _sheet<String>(context, 'التصنيف', [
      for (final x in options) (x.id, x.name, CategoryIcons.getIcon(x.iconKey)),
    ]);
    if (picked != null) widget.onChanged(c.copyWith(categoryId: picked));
  }

  Future<void> _pickAccount(BuildContext context, {required bool to}) async {
    final currency = CurrencyEra.forCurrency(c.enteredCurrencyEra.currencyCode);
    final accounts = widget.accounts
        .where((a) => a.currencyCode == currency.currencyCode)
        .toList();
    if (accounts.isEmpty) {
      await AccountEditorSheet.show(context, presetCurrency: currency);
      return;
    }
    final picked = await _sheet<String>(context, to ? 'إلى الحساب' : 'الحساب', [
      for (final a in accounts)
        (
          a.id,
          a.name,
          switch (a.type) {
            AccountType.cash => Icons.payments_outlined,
            AccountType.wallet => Icons.phone_android_rounded,
            AccountType.other => Icons.account_balance_outlined,
          },
        ),
    ]);
    if (picked == null) return;
    widget.onChanged(
      to ? c.copyWith(toAccountId: picked) : c.copyWith(accountId: picked),
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final current = c.occurredAtUtc.toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(now) ? now : current,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (picked == null) return;
    final at = DateTime(
      picked.year,
      picked.month,
      picked.day,
      current.hour,
      current.minute,
    );
    widget.onChanged(c.copyWith(occurredAtUtc: at.toUtc()));
  }

  Future<T?> _sheet<T>(
    BuildContext context,
    String title,
    List<(T, String, IconData)> options,
  ) {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(title, style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 8),
              for (final (value, label, icon) in options)
                ListTile(
                  leading: AppIconTile(icon: icon, size: 36),
                  title: Text(label),
                  onTap: () => Navigator.pop(ctx, value),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
