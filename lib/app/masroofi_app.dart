import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/notifications/local_notification_service.dart';
import '../core/notifications/transaction_alerts_service.dart';
import '../core/security/app_lock_gate.dart';
import '../features/settings/presentation/settings_controller.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

/// ويدجت التطبيق الرئيسي MasroofiApp
class MasroofiApp extends ConsumerWidget {
  const MasroofiApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(receivedPushNotificationsProvider, (_, _) {});
    // إشعار نظام عند كل مصروف/دخل/سحب يُسجَّل (صوتياً أو يدوياً).
    ref.listen(transactionAlertsProvider, (_, _) {});
    final settingsAsync = ref.watch(settingsControllerProvider);
    final router = ref.watch(appRouterProvider);

    final settings = settingsAsync.asData?.value;
    final flutterThemeMode =
        settings?.themeMode.flutterThemeMode ?? ThemeMode.system;
    final isReducedMotion = settings?.reducedMotion ?? false;

    return MaterialApp.router(
      title: appFlavor == 'qa' ? 'مصروفي QA' : 'مصروفي',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: flutterThemeMode,
      routerConfig: router,
      locale: const Locale('ar', 'SY'),
      supportedLocales: const [Locale('ar', 'SY'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final lockedContent = AppLockGate(
          child: child ?? const SizedBox.shrink(),
        );
        return Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: mediaQuery.copyWith(
              disableAnimations:
                  isReducedMotion || mediaQuery.disableAnimations,
            ),
            child: appFlavor == 'qa'
                ? Banner(
                    message: 'QA',
                    location: BannerLocation.topEnd,
                    child: lockedContent,
                  )
                : lockedContent,
          ),
        );
      },
    );
  }
}
