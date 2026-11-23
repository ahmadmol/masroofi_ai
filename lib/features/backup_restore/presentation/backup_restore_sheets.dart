import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/design_system/components/app_buttons.dart';
import '../../../core/design_system/components/app_card.dart';
import '../../../core/design_system/tokens/app_radius.dart';
import '../../../core/design_system/tokens/app_spacing.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ledger/ledger_read_model_provider.dart';
import '../../../core/money/currency_era.dart';
import '../../../core/money/money_amount.dart';
import '../../../core/money/money_formatter.dart';
import '../../../core/platform/android_documents.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/backup_restore_service.dart';
import '../domain/backup_manifest.dart';

String _documentError(Object error, String fallback) =>
    error is PlatformException && error.code == 'DOCUMENT_TOO_LARGE'
    ? 'الملف أكبر من الحد المسموح (200 ميغابايت).'
    : FailureMessages.forUser(error, fallback: fallback);

Future<void> _discardStaging(Directory staging) async {
  try {
    await staging.delete(recursive: true);
  } on FileSystemException {
    // This is an operation-specific directory managed by Android's cache.
  }
}

/// نافذة إنشاء نسخة احتياطية مشفرة
class CreateBackupSheet extends ConsumerStatefulWidget {
  const CreateBackupSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => const CreateBackupSheet(),
    );
  }

  @override
  ConsumerState<CreateBackupSheet> createState() => _CreateBackupSheetState();
}

class _CreateBackupSheetState extends ConsumerState<CreateBackupSheet> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _descController = TextEditingController();
  bool _isLoading = false;
  String? _error;
  File? _createdFile;
  Directory? _staging;
  String? _savedName;
  bool _savedInternally = false;

  @override
  void dispose() {
    final staging = _staging;
    if (staging != null) unawaited(_discardStaging(staging));
    _passwordController.dispose();
    _confirmController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _createBackup() async {
    final pass = _passwordController.text;
    final confirm = _confirmController.text;

    if (pass.isEmpty) {
      setState(() => _error = 'يرجى إدخال كلمة مرور لحماية النسخة');
      return;
    }
    if (pass.length < 6) {
      setState(() => _error = 'كلمة المرور يجب أن تكون 6 خانات على الأقل');
      return;
    }
    if (pass != confirm) {
      setState(() => _error = 'كلمتا المرور غير متطابقتين');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final service = ref.read(backupRestoreServiceProvider);
      final description = _descController.text.trim();
      final cache = await getTemporaryDirectory();
      final staging = await cache.createTemp('masroofi-backup-');
      if (!mounted) {
        await _discardStaging(staging);
        return;
      }
      _staging = staging;
      final file = await service.createEncryptedBackup(
        password: pass,
        description: description.isEmpty ? null : description,
        targetDir: staging,
      );

      if (!mounted) return;
      _passwordController.clear();
      _confirmController.clear();
      setState(() {
        _isLoading = false;
        _createdFile = file;
      });
    } catch (_) {
      final staging = _staging;
      _staging = null;
      if (staging != null) await _discardStaging(staging);
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'تعذّر إنشاء النسخة. تحقق من المساحة المتاحة وحاول مرة أخرى.';
      });
    }
  }

  Future<void> _savePrepared({required bool insideApp}) async {
    final file = _createdFile;
    if (file == null || _isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (insideApp) {
        final directory = await ref
            .read(appDirectoriesProvider)
            .getBackupsDir();
        await file.copy(p.join(directory.path, p.basename(file.path)));
        if (mounted) setState(() => _savedInternally = true);
      } else {
        final timestamp = DateFormat(
          'yyyy-MM-dd_HHmm',
          'en',
        ).format(DateTime.now());
        final name = await const AndroidDocuments().save(
          source: file,
          suggestedName: 'masroofi_backup_$timestamp.masroofi_bak',
          mimeType: 'application/octet-stream',
        );
        if (mounted && name != null) setState(() => _savedName = name);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _documentError(
            error,
            'تعذّر حفظ النسخة في الموقع المختار. اختر موقعاً آخر وحاول مجدداً.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isLoading,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        padding: EdgeInsets.only(
          left: AppSpacing.s20,
          right: AppSpacing.s20,
          top: AppSpacing.s20,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.s20,
        ),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: AppRadius.br8,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s16),

                Row(
                  children: [
                    Icon(
                      Icons.enhanced_encryption_rounded,
                      color: theme.colorScheme.primary,
                      size: 26,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(
                      'إنشاء نسخة احتياطية مشفرة',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),

                Text(
                  'تشمل النسخة المشفرة الحركات والحسابات والإعدادات. '
                  'التسجيلات والمسودات وحزمة الصوت تبقى على هذا الجهاز.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.s16),

                if (_createdFile != null) ...[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.s16),
                    backgroundColor: const Color(
                      0xFF10B981,
                    ).withValues(alpha: 0.1),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF10B981),
                          size: 48,
                        ),
                        const SizedBox(height: AppSpacing.s8),
                        Text(
                          'النسخة المشفرة جاهزة للحفظ',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        if (_savedName != null)
                          Text(
                            'تم الحفظ باسم $_savedName',
                            textAlign: TextAlign.center,
                          ),
                        if (_savedInternally)
                          const Text('تم حفظ نسخة داخل التطبيق'),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppButton.filled(
                    label: 'حفظ النسخة في…',
                    isFullWidth: true,
                    isLoading: _isLoading,
                    onPressed: _isLoading
                        ? null
                        : () => _savePrepared(insideApp: false),
                  ),
                  TextButton(
                    onPressed: _isLoading || _savedInternally
                        ? null
                        : () => _savePrepared(insideApp: true),
                    child: const Text('الاحتفاظ بنسخة داخل التطبيق'),
                  ),
                ] else ...[
                  TextField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'كلمة مرور النسخة الاحتياطية',
                      hintText: 'اختر كلمة مرور قوية',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      border: OutlineInputBorder(borderRadius: AppRadius.br12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  TextField(
                    controller: _confirmController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'تأكيد كلمة المرور',
                      hintText: 'أعد إدخال كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      border: OutlineInputBorder(borderRadius: AppRadius.br12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  TextField(
                    controller: _descController,
                    decoration: InputDecoration(
                      labelText: 'ملاحظة أو وصف للنسخة (اختياري)',
                      hintText: 'مثال: نسخة قبل السفر',
                      prefixIcon: const Icon(Icons.note_alt_outlined),
                      border: OutlineInputBorder(borderRadius: AppRadius.br12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s12),

                  AppButton.filled(
                    label: _isLoading
                        ? 'جارٍ التشفير والحفظ...'
                        : 'إنشاء النسخة المشفرة',
                    isFullWidth: true,
                    isLoading: _isLoading,
                    onPressed: _isLoading ? null : _createBackup,
                  ),
                ],
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                TextButton(
                  onPressed: _isLoading ? null : () => Navigator.pop(context),
                  child: const Text('إغلاق'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// نافذة استعادة نسخة احتياطية مع المعاينة ونقطة التراجع
class RestoreBackupSheet extends ConsumerStatefulWidget {
  const RestoreBackupSheet({super.key, this.recoveryService});

  final BackupRestoreService? recoveryService;

  static Future<bool?> show(
    BuildContext context, {
    BackupRestoreService? recoveryService,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => RestoreBackupSheet(recoveryService: recoveryService),
    );
  }

  @override
  ConsumerState<RestoreBackupSheet> createState() => _RestoreBackupSheetState();
}

class _RestoreBackupSheetState extends ConsumerState<RestoreBackupSheet> {
  final _passwordController = TextEditingController();
  List<File> _availableBackups = [];
  File? _selectedFile;
  ImportedDocument? _externalDocument;
  BackupPreview? _preview;
  bool _isLoading = false;
  String? _error;
  bool _restoreSuccess = false;

  BackupRestoreService get _service =>
      widget.recoveryService ?? ref.read(backupRestoreServiceProvider);

  @override
  void initState() {
    super.initState();
    _loadAvailableBackups();
  }

  @override
  void dispose() {
    final external = _externalDocument;
    if (external != null) unawaited(external.discard());
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadAvailableBackups() async {
    setState(() => _isLoading = true);
    try {
      final files = await _service.listAvailableBackups();
      if (!mounted) return;
      setState(() {
        _availableBackups = files;
        _isLoading = false;
      });
      if (files.isNotEmpty) await _selectInternal(files.first);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'تعذّر قراءة قائمة النسخ داخل التطبيق.';
      });
    }
  }

  Future<void> _selectInternal(File? file) async {
    if (file == null || _isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _selectBackup(file);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّرت قراءة النسخة المختارة.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectExternal() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    ImportedDocument? incoming;
    try {
      incoming = await const AndroidDocuments().open(mimeTypes: ['*/*']);
      if (incoming != null && mounted) {
        await _selectBackup(incoming.file, external: incoming);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _documentError(
            error,
            'تعذّر فتح الملف المختار. تحقق من توفره وحاول مرة أخرى.',
          ),
        );
      }
    } finally {
      if (incoming != null && !identical(incoming, _externalDocument)) {
        await incoming.discard();
      }
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectBackup(File file, {ImportedDocument? external}) async {
    final matchesHeader = await BackupRestoreService.hasBackupHeader(file);
    if (!mounted) return;
    final previousDocument = _externalDocument;
    _passwordController.clear();
    setState(() {
      _selectedFile = matchesHeader ? file : null;
      _externalDocument = matchesHeader ? external : null;
      _preview = null;
      _error = matchesHeader ? null : 'هذا الملف ليس نسخة مصروفي';
    });
    await previousDocument?.discard();
  }

  Future<void> _previewBackup() async {
    if (_selectedFile == null) {
      setState(() => _error = 'يرجى اختيار ملف النسخة');
      return;
    }
    final pass = _passwordController.text;
    if (pass.isEmpty) {
      setState(() => _error = 'أدخل كلمة المرور لمعاينة النسخة');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final preview = await _service.previewBackup(
        backupFile: _selectedFile!,
        password: pass,
      );

      if (!mounted) return;
      setState(() {
        _preview = preview;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = FailureMessages.forUser(
          error,
          fallback: 'فشلت المعاينة. تحقق من كلمة المرور وسلامة الملف.',
        );
      });
    }
  }

  Future<void> _confirmRestore() async {
    final preview = _preview;
    if (_selectedFile == null ||
        _isLoading ||
        preview == null ||
        !preview.isCompatible ||
        !preview.integrityVerified) {
      return;
    }
    final pass = _passwordController.text;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final recovering = widget.recoveryService != null;
      await _service.restoreBackup(
        backupFile: _selectedFile!,
        password: pass,
        recoverCorruptLedger: recovering,
      );

      if (!mounted) return;
      if (!recovering) {
        ref.invalidate(ledgerReadModelProvider);
        ref.invalidate(settingsControllerProvider);
      }
      _passwordController.clear();

      setState(() {
        _isLoading = false;
        _restoreSuccess = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'تعذّرت الاستعادة. تحقق من النسخة وحاول مرة أخرى.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const era = CurrencyEra.newEra;

    return PopScope(
      canPop: !_isLoading,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        padding: EdgeInsets.only(
          left: AppSpacing.s20,
          right: AppSpacing.s20,
          top: AppSpacing.s20,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.s20,
        ),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: AppRadius.br8,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s16),

                Row(
                  children: [
                    Icon(
                      Icons.settings_backup_restore_rounded,
                      color: theme.colorScheme.primary,
                      size: 26,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(
                      'استعادة نسخة احتياطية',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s8),

                if (_restoreSuccess) ...[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.s16),
                    backgroundColor: const Color(
                      0xFF10B981,
                    ).withValues(alpha: 0.1),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF10B981),
                          size: 48,
                        ),
                        const SizedBox(height: AppSpacing.s8),
                        Text(
                          'تمت استعادة الدفتر المالي بنجاح!',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF065F46),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s4),
                        const Text(
                          'تم تحديث جميع الحسابات والمعاملات والديون، وتم حفظ نقطة تراجع لدفترك السابق.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppButton.filled(
                    label: 'تم',
                    isFullWidth: true,
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _selectExternal,
                    icon: const Icon(Icons.folder_open_outlined),
                    label: const Text('اختيار ملف نسخة…'),
                  ),
                  if (_externalDocument != null)
                    Text(_externalDocument!.displayName),
                  if (_availableBackups.isNotEmpty)
                    DropdownButtonFormField<File>(
                      key: ValueKey(_selectedFile),
                      isExpanded: true,
                      initialValue: _externalDocument == null
                          ? _selectedFile
                          : null,
                      decoration: InputDecoration(
                        labelText: 'نسخ داخل التطبيق',
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.br12,
                        ),
                      ),
                      items: _availableBackups.map((f) {
                        final name = f.path.split(Platform.pathSeparator).last;
                        return DropdownMenuItem(
                          value: f,
                          child: Text(name, style: theme.textTheme.bodySmall),
                        );
                      }).toList(),
                      onChanged: _isLoading ? null : _selectInternal,
                    ),
                  const SizedBox(height: AppSpacing.s12),

                  if (_selectedFile != null)
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      enabled: !_isLoading,
                      onChanged: (_) {
                        if (_preview != null) setState(() => _preview = null);
                      },
                      decoration: InputDecoration(
                        labelText: 'كلمة مرور فك التشفير',
                        hintText: 'أدخل كلمة المرور',
                        prefixIcon: const Icon(Icons.password_rounded),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.br12,
                        ),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.s12),

                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.s8),
                      child: Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                  if (_preview == null)
                    AppButton.filled(
                      label: _isLoading
                          ? 'جارٍ الفحص والمعاينة...'
                          : 'معاينة النسخة',
                      isFullWidth: true,
                      isLoading: _isLoading,
                      onPressed: _isLoading || _selectedFile == null
                          ? null
                          : _previewBackup,
                    )
                  else ...[
                    // بطاقة المعاينة
                    AppCard(
                      padding: const EdgeInsets.all(AppSpacing.s16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.preview_rounded,
                                color: Colors.blue,
                              ),
                              const SizedBox(width: AppSpacing.s8),
                              Text(
                                'معاينة محتوى النسخة',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: AppSpacing.s16),
                          _buildPreviewRow(
                            'عدد الأحداث المسجلة:',
                            '${_preview!.manifest.eventCount} حدث',
                          ),
                          _buildPreviewRow(
                            'عدد المعاملات المالية:',
                            '${_preview!.manifest.transactionCount} معاملة',
                          ),
                          _buildPreviewRow(
                            'عدد الحسابات والمحافظ:',
                            '${_preview!.manifest.accountCount} حساب',
                          ),
                          _buildPreviewRow(
                            'عدد الديون والسلف:',
                            '${_preview!.manifest.debtCount} دين',
                          ),
                          if (_preview!.integrityVerified) ...[
                            _buildPreviewRow(
                              'إجمالي المصاريف:',
                              MoneyFormatter.format(
                                amount: MoneyAmount.fromQirsh(
                                  _preview!.totalExpenseNewSypQirsh,
                                ),
                                era: era,
                              ),
                            ),
                            _buildPreviewRow(
                              'صافي الثروة المحسوب:',
                              _preview!.totalNetWealthNewSypQirsh != null
                                  ? MoneyFormatter.format(
                                      amount: MoneyAmount.fromQirsh(
                                        _preview!.totalNetWealthNewSypQirsh!,
                                      ),
                                      era: era,
                                    )
                                  : 'غير محدد بالكامل',
                            ),
                            const SizedBox(height: AppSpacing.s8),
                            Row(
                              children: [
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Colors.green,
                                  size: 18,
                                ),
                                const SizedBox(width: AppSpacing.s4),
                                Expanded(
                                  child: Text(
                                    'بصمات الأحداث والعدادات متطابقة',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurface,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s16),

                    if (!_preview!.integrityVerified) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.s12),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.1),
                          borderRadius: AppRadius.br12,
                          border: Border.all(
                            color: Colors.red.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Colors.red,
                              size: 20,
                            ),
                            const SizedBox(width: AppSpacing.s8),
                            Expanded(
                              child: Text(
                                _preview!.compatibilityWarning ??
                                    'تعذّر التحقق من سلامة النسخة. الاستعادة غير متاحة.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.red.shade800,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s16),
                    ],

                    Text(
                      widget.recoveryService == null
                          ? 'سيحفظ التطبيق نقطة تراجع مشفرة لدفترك الحالي قبل الاستعادة.'
                          : 'سيحفظ التطبيق ملفات الدفتر الحالية داخل لقطة مشفرة ثم يستعيد الدفتر المختار. تبقى إعدادات التطبيق الحالية محفوظة.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s16),

                    AppButton.filled(
                      label: _isLoading
                          ? 'جارٍ الاستعادة الذرية...'
                          : 'تأكيد استعادة الدفتر',
                      isFullWidth: true,
                      isLoading: _isLoading,
                      onPressed:
                          (_isLoading ||
                              !_preview!.integrityVerified ||
                              !_preview!.isCompatible)
                          ? null
                          : _confirmRestore,
                    ),
                  ],
                  TextButton(
                    onPressed: _isLoading ? null : () => Navigator.pop(context),
                    child: const Text('إغلاق'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

/// نافذة تصدير البيانات إلى CSV أو JSON
class ExportDataSheet extends ConsumerStatefulWidget {
  const ExportDataSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ExportDataSheet(),
    );
  }

  @override
  ConsumerState<ExportDataSheet> createState() => _ExportDataSheetState();
}

class _ExportDataSheetState extends ConsumerState<ExportDataSheet> {
  bool _isLoading = false;
  String? _status;

  Future<void> _export({required bool csv}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _status = null;
    });
    Directory? staging;
    try {
      final service = ref.read(backupRestoreServiceProvider);
      staging = await (await getTemporaryDirectory()).createTemp(
        'masroofi-export-',
      );
      final file = csv
          ? await service.exportCsv(targetDir: staging)
          : await service.exportJson(targetDir: staging);
      if (!mounted) return;
      final name = await const AndroidDocuments().save(
        source: file,
        suggestedName: p.basename(file.path),
        mimeType: csv ? 'text/csv' : 'application/json',
      );
      if (mounted && name != null) {
        setState(() => _status = 'تم حفظ الملف باسم $name');
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _status = _documentError(
            error,
            'تعذّر التصدير. تحقق من المساحة المتاحة أو اختر موقعاً آخر.',
          ),
        );
      }
    } finally {
      if (staging != null) await _discardStaging(staging);
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.s20),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: AppRadius.br8,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),

            Row(
              children: [
                Icon(
                  Icons.file_download_rounded,
                  color: theme.colorScheme.primary,
                  size: 26,
                ),
                const SizedBox(width: AppSpacing.s8),
                Text(
                  'تصدير البيانات المالية',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s8),

            Text(
              'تصدير حركاتك وديونك لملف مستقل يمكن فتحه في Excel أو تطبيقات إدارة الأموال.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.s12),

            Container(
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                borderRadius: AppRadius.br12,
                border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.lock_open_rounded,
                    color: Colors.amber,
                    size: 20,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      'ملفات التصدير غير مشفّرة وتحتوي على بيانات مالية. اختر مكاناً مناسباً لحفظها عبر منتقي الملفات.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.amber.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s20),

            if (_status != null) ...[
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: Text(
                  _status!,
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
            ],

            const Text(
              'المبالغ بالليرة الجديدة. يضم ملف CSV المعادل بالليرة القديمة للرجوع إليه.',
            ),
            const SizedBox(height: AppSpacing.s8),
            AppButton.filled(
              label: 'تصدير كـ CSV (Excel عربي متوافق)',
              isLoading: _isLoading,
              isFullWidth: true,
              onPressed: _isLoading ? null : () => _export(csv: true),
            ),
            const SizedBox(height: AppSpacing.s12),

            AppButton.outlined(
              label: 'تصدير كـ JSON (دفتر مهيكل كامل)',
              isFullWidth: true,
              onPressed: _isLoading ? null : () => _export(csv: false),
            ),
          ],
        ),
      ),
    );
  }
}
