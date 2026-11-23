import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/money/money_parser.dart';
import '../data/event_sourced_accounts_repository.dart';
import '../domain/financial_account.dart';

/// نافذة إضافة أو تعديل الحساب المالي
class AccountEditorSheet extends ConsumerStatefulWidget {
  const AccountEditorSheet({super.key, this.initialAccount});

  final FinancialAccount? initialAccount;

  static Future<void> show(
    BuildContext context, {
    FinancialAccount? initialAccount,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AccountEditorSheet(initialAccount: initialAccount),
    );
  }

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
      final parsed = MoneyParser.tryParseNewSyp(balanceText);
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
            backgroundColor: Colors.red,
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
      await ref.read(accountsRepositoryProvider).archiveAccount(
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

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.r28),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.s20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isEditing ? 'تعديل الحساب' : 'إضافة حساب جديد',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),

              TextField(
                controller: _nameController,
                autofocus: !_isEditing,
                decoration: InputDecoration(
                  labelText: 'اسم الحساب',
                  hintText: 'مثال: محفظتي، نقدي، حساب العمل...',
                  errorText: _nameError,
                  border: OutlineInputBorder(borderRadius: AppRadius.br16),
                ),
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              // نوع الحساب
              Text(
                'نوع الحساب',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: AccountType.values.map((type) {
                  final isSelected = _selectedType == type;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ChoiceChip(
                        label: Text(type.displayName),
                        selected: isSelected,
                        onSelected: (_) => setState(() => _selectedType = type),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.s16),

              // الرصيد الافتتاحي
              Text(
                'الرصيد الافتتاحي (اختياري)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'رصيد البداية يدخل مرة واحدة ولا يُسجل كدخل مكتسب. تركه فارغاً يعني أن الرصيد غير محدد.',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _openingBalanceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  hintText: '0 (أو اتركه فارغاً)',
                  suffixText: 'ل.س',
                  errorText: _balanceError,
                  border: OutlineInputBorder(borderRadius: AppRadius.br16),
                ),
                onChanged: (_) {
                  if (_balanceError != null) {
                    setState(() => _balanceError = null);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.s16),

              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  value: _isPrimary,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('تعيين كحساب افتراضي للإدخال السريع'),
                  onChanged: (val) => setState(() => _isPrimary = val ?? false),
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
              if (widget.initialAccount?.archived == false)
                TextButton(
                  onPressed: _isSaving ? null : _archive,
                  child: const Text('أرشفة الحساب'),
                ),
              const SizedBox(height: AppSpacing.s12),
            ],
          ),
        ),
      ),
    );
  }
}
