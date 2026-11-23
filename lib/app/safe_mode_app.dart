import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/design_system/components/app_error_state.dart';
import '../core/errors/failure_messages.dart';
import '../core/storage/storage_failure.dart';
import '../features/backup_restore/data/backup_restore_service.dart';
import '../features/backup_restore/presentation/backup_restore_sheets.dart';
import 'theme/app_theme.dart';

class SafeModeApp extends StatefulWidget {
  const SafeModeApp({
    super.key,
    required this.failure,
    required this.retry,
    this.recoveryService,
  });

  final Object failure;
  final Future<void> Function() retry;
  final BackupRestoreService? recoveryService;

  @override
  State<SafeModeApp> createState() => _SafeModeAppState();
}

class _SafeModeAppState extends State<SafeModeApp> {
  bool _retrying = false;

  @override
  void dispose() {
    unawaited(widget.recoveryService?.eventStore.dispose());
    super.dispose();
  }

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await widget.retry();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final incompatible =
        widget.failure is UnsupportedSchemaVersionFailure ||
        widget.failure is RequiresNewerAppVersionFailure;
    final message = FailureMessages.forUser(
      widget.failure,
      fallback:
          'تعذّر قراءة دفتر الحسابات. أعد المحاولة بعد التحقق من التخزين.',
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar', 'SY'),
      supportedLocales: const [Locale('ar', 'SY'), Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  AppErrorState(
                    title: 'تعذّر فتح دفتر الحسابات',
                    message: message,
                    onRetry: incompatible || _retrying ? null : _retry,
                  ),
                  if (!incompatible && widget.recoveryService != null)
                    Builder(
                      builder: (pageContext) => OutlinedButton(
                        onPressed: _retrying
                            ? null
                            : () async {
                                final recovered = await RestoreBackupSheet.show(
                                  pageContext,
                                  recoveryService: widget.recoveryService,
                                );
                                if (recovered == true && mounted) {
                                  await _retry();
                                }
                              },
                        child: const Text('استعادة من نسخة احتياطية'),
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
