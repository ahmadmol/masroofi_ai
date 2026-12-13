import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_primitives.dart';
import '../../../core/design_system/tokens/app_motion.dart';
import '../../../core/design_system/tokens/finance_colors.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../data/event_sourced_accounts_repository.dart';
import '../domain/financial_account.dart';
import 'money_hub_widgets.dart';

/// نافذة إضافة أو تعديل الحساب المالي
class AccountEditorSheet extends ConsumerStatefulWidget {
  const AccountEditorSheet({
    super.key,
    this.initialAccount,
    this.presetName,
    this.presetType,
    this.presetCurrency = CurrencyEra.newEra,
  });

  final FinancialAccount? initialAccount;

  /// اسم مقترح عند الإنشاء (مثل «شام كاش»).
  final String? presetName;

  /// نوع مقترح عند الإنشاء.
  final AccountType? presetType;
  final CurrencyEra presetCurrency;

  static Future<void> show(
    BuildContext context, {
    FinancialAccount? initialAccount,
    String? presetName,
    AccountType? presetType,
    CurrencyEra presetCurrency = CurrencyEra.newEra,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AccountEditorSheet(
        initialAccount: initialAccount,
        presetName: presetName,
        presetType: presetType,
        presetCurrency: presetCurrency,
      ),
    );
  }

  /// أيقونة نوع الحساب.
  static IconData iconFor(AccountType type) => switch (type) {
    AccountType.cash => Icons.payments_rounded,
    AccountType.wallet => Icons.account_balance_wallet_rounded,
    AccountType.other => Icons.account_balance_rounded,
  };

  static String hintFor(AccountType type) => switch (type) {
    AccountType.cash => 'الكاش اللي معك أو بالبيت',
    AccountType.wallet => 'شام كاش، سيريتل كاش، MTN كاش…',
    AccountType.other => 'حساب بنكي، صندوق توفير…',
  };

  @override
  ConsumerState<AccountEditorSheet> createState() => _AccountEditorSheetState();
}

class _AccountEditorSheetState extends ConsumerState<AccountEditorSheet> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _openingBalanceController =
      TextEditingController();
  late final String _editorSessionId = const Uuid().v4();
  final _accountEdits = <String, ({Object? value, String key})>{};
  AccountType _selectedType = AccountType.cash;
  late CurrencyEra _currency;
  bool _isPrimary = false;
  bool _isSaving = false;
  String? _nameError;
  String? _balanceError;
  String _initialBalanceText = '';

  bool get _isEditing => widget.initialAccount != null;

  @override
  void initState() {
    super.initState();
    final acc = widget.initialAccount;
    _currency = acc == null
        ? widget.presetCurrency
        : CurrencyEra.forCurrency(acc.currencyCode);
    if (acc == null) {
      _nameController.text = widget.presetName ?? '';
      _selectedType = widget.presetType ?? AccountType.cash;
    }
    if (acc != null) {
      _nameController.text = acc.name;
      _selectedType = acc.type;
      _isPrimary = acc.isPrimary;
      if (acc.hasKnownOpeningBalance) {
        final amount = MoneyAmount.fromQirsh(acc.openingBalanceQirsh!);
        _initialBalanceText = MoneyFormatter.format(
          amount: amount,
          includeCurrency: false,
        );
        _openingBalanceController.text = _initialBalanceText;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  String _editKey(String action, Object? value) {
    final previous = _accountEdits[action];
    if (previous != null && previous.value == value) return previous.key;
    final key = 'form:acc_$action:$_editorSessionId:${const Uuid().v4()}';
    _accountEdits[action] = (value: value, key: key);
    return key;
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'يرجى إدخال اسم الحساب');
      return;
    }

    int? openingQirsh;
    final balanceText = _openingBalanceController.text.trim();
    if (balanceText == _initialBalanceText) {
      openingQirsh = widget.initialAccount?.openingBalanceQirsh;
    } else if (balanceText.isNotEmpty) {
      final parsed = MoneyParser.tryParseForCurrency(balanceText, _currency);
      if (parsed == null || parsed.isNegative) {
        setState(
          () => _balanceError = 'يرجى إدخال مبلغ صالح (أو اتركه فارغاً)',
        );
        return;
      }
      openingQirsh = parsed.newSypQirsh;
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(accountsRepositoryProvider);
      if (_isEditing) {
        final acc = widget.initialAccount!;
        if (acc.name != name || _accountEdits.containsKey('rename')) {
          await repo.renameAccount(
            accountId: acc.id,
            newName: name,
            idempotencyKey: _editKey('rename', name),
          );
        }
        if (acc.openingBalanceQirsh != openingQirsh ||
            _accountEdits.containsKey('opening')) {
          await repo.setOpeningBalance(
            accountId: acc.id,
            openingBalanceQirsh: openingQirsh,
            idempotencyKey: _editKey('opening', openingQirsh),
          );
        }
        if (_isPrimary && !acc.isPrimary) {
          await repo.setDefaultAccount(
            acc.id,
            idempotencyKey: 'form:acc_default:${acc.id}:$_editorSessionId',
          );
        }
      } else {
        await repo.createAccount(
          name: name,
          type: _selectedType,
          currencyCode: _currency.currencyCode,
          openingBalanceQirsh: openingQirsh,
          isPrimary: _isPrimary,
          idempotencyKey: 'form:acc_create:$_editorSessionId',
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing ? 'تم تحديث الحساب' : 'تم إنشاء الحساب بنجاح',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              FailureMessages.forUser(
                e,
                fallback: 'تعذّر حفظ الحساب. راجع البيانات وحاول مجدداً.',
              ),
            ),
            backgroundColor: context.finance.expense,
          ),
        );
      }
    }
  }

  Future<void> _archive() async {
    final account = widget.initialAccount;
    final ledger = ref.read(ledgerReadModelProvider).asData?.value;
    if (_isSaving || account == null || ledger == null) return;
    if (ledger.primaryAccount?.id == account.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عيّن حساباً افتراضياً آخر قبل الأرشفة.')),
      );
      return;
    }
    final balance = ledger.getAccountBalanceQirsh(account.id);
    final message = balance == null
        ? 'رصيد هذا الحساب غير محدد. ستبقى حركاته في السجل والتقارير.'
        : balance == 0
        ? 'ستبقى حركات هذا الحساب في السجل والتقارير.'
        : 'الأرشفة تستبعد الحساب من إجمالي الرصيد النقدي. راجع رصيده أو حوّله قبل المتابعة.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('أرشفة الحساب'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأكيد الأرشفة'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref
          .read(accountsRepositoryProvider)
          .archiveAccount(
            account.id,
            idempotencyKey: 'form:acc_archive:${account.id}:$_editorSessionId',
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            FailureMessages.forUser(
              error,
              fallback: 'تعذّرت الأرشفة. راجع الحساب الافتراضي وحاول مجدداً.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;

    return HubSheetFrame(
      title: _isEditing ? 'تعديل الحساب' : 'إضافة حساب جديد',
      subtitle: _isEditing
          ? _selectedType.displayName
          : 'نقدي، محفظة إلكترونية، أو أي حساب تاني',
      icon: AccountEditorSheet.iconFor(_selectedType),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            autofocus: !_isEditing && widget.presetName == null,
            decoration: InputDecoration(
              labelText: 'اسم الحساب',
              hintText: 'مثال: كاش البيت، شام كاش، حساب الشغل…',
              errorText: _nameError,
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
            ),
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: AppSpacing.s16),
          HubFieldLabel(
            'نوع الحساب',
            helper: _isEditing ? 'لا يمكن تغيير النوع بعد الإنشاء.' : null,
          ),
          Row(
            children: [
              for (final type in AccountType.values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _TypeOption(
                      icon: AccountEditorSheet.iconFor(type),
                      label: type.displayName,
                      selected: _selectedType == type,
                      onTap: _isEditing
                          ? null
                          : () => setState(() => _selectedType = type),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.s6),
          Text(
            AccountEditorSheet.hintFor(_selectedType),
            style: theme.textTheme.bodySmall?.copyWith(color: f.textMuted),
          ),
          if (!_isEditing && _selectedType == AccountType.wallet) ...[
            const SizedBox(height: AppSpacing.s8),
            Wrap(
              spacing: AppSpacing.s8,
              runSpacing: AppSpacing.s6,
              children: [
                for (final name in const ['شام كاش', 'سيريتل كاش', 'MTN كاش'])
                  ActionChip(
                    label: Text(name),
                    avatar: const Icon(Icons.bolt_rounded, size: 16),
                    onPressed: () => setState(() {
                      _nameController.text = name;
                      _nameError = null;
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.s16),
          const HubFieldLabel(
            'الرصيد الافتتاحي (اختياري)',
            helper:
                'رصيد البداية يدخل مرة واحدة ولا يُسجل كدخل مكتسب. تركه فارغاً يعني أن الرصيد غير محدد.',
          ),
          if (!_isEditing) ...[
            SegmentedButton<CurrencyEra>(
              segments: const [
                ButtonSegment(
                  value: CurrencyEra.newEra,
                  label: Text('ليرة سورية جديدة'),
                ),
                ButtonSegment(value: CurrencyEra.usd, label: Text('دولار')),
              ],
              selected: {_currency},
              onSelectionChanged: _isSaving
                  ? null
                  : (values) => setState(() => _currency = values.single),
            ),
            const SizedBox(height: AppSpacing.s12),
          ],
          TextField(
            controller: _openingBalanceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              hintText: '0 (أو اتركه فارغاً)',
              suffixText: _currency.abbreviation,
              errorText: _balanceError,
              border: OutlineInputBorder(borderRadius: AppRadius.br12),
            ),
            onChanged: (_) {
              if (_balanceError != null) {
                setState(() => _balanceError = null);
              }
            },
          ),
          const SizedBox(height: AppSpacing.s12),
          Material(
            color: _isPrimary ? f.goldSoft : theme.colorScheme.surface,
            borderRadius: AppRadius.br16,
            child: SwitchListTile(
              value: _isPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.br16,
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              secondary: AppIconTile(
                icon: Icons.star_rounded,
                color: f.gold,
                size: 36,
              ),
              title: const Text('الحساب الافتراضي'),
              subtitle: const Text('يُختار تلقائياً عند الإدخال السريع'),
              onChanged: (val) => setState(() => _isPrimary = val),
            ),
          ),
          const SizedBox(height: AppSpacing.s20),
          AppButton.filled(
            isFullWidth: true,
            label: _isSaving
                ? 'جارٍ الحفظ...'
                : (_isEditing ? 'حفظ التعديلات' : 'إنشاء الحساب'),
            onPressed: _isSaving ? null : _save,
          ),
          if (widget.initialAccount?.archived == false) ...[
            const SizedBox(height: AppSpacing.s8),
            AppButton.text(
              isFullWidth: true,
              icon: const Icon(Icons.archive_outlined, size: 18),
              foregroundColor: f.expense,
              label: 'أرشفة الحساب',
              onPressed: _isSaving ? null : _archive,
            ),
          ],
        ],
      ),
    );
  }
}

class _TypeOption extends StatelessWidget {
  const _TypeOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = context.finance;
    final primary = theme.colorScheme.primary;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedOpacity(
        duration: AppMotion.of(context, AppMotion.fast),
        opacity: onTap == null && !selected ? 0.5 : 1,
        child: Material(
          color: selected ? f.surfaceMint : theme.colorScheme.surface,
          borderRadius: AppRadius.br16,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.br16,
            child: AnimatedContainer(
              duration: AppMotion.of(context, AppMotion.fast),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              decoration: BoxDecoration(
                borderRadius: AppRadius.br16,
                border: Border.all(
                  color: selected ? primary : theme.colorScheme.outlineVariant,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Column(
                children: [
                  Icon(icon, color: selected ? primary : f.textMuted),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected ? primary : f.textMuted,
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
}
