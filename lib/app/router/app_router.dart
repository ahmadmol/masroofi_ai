import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../app_shell.dart';
import '../../core/design_system/tokens/app_motion.dart';
import '../../features/accounts/presentation/accounts_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';

import '../../features/debts/presentation/debt_details_screen.dart';
import 'route_names.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(settingsControllerProvider, (_, _) => notifyListeners());
  }
}

/// مزود GoRouter الرئيسي للتطبيق
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);

  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: RouteNames.dashboard,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final settingsAsync = ref.read(settingsControllerProvider);
      final settings = settingsAsync.asData?.value;
      if (settings == null) return null;

      final isOnboarding = state.matchedLocation == RouteNames.onboarding;
      if (!settings.onboardingCompleted) {
        return isOnboarding ? null : RouteNames.onboarding;
      }
      if (isOnboarding) {
        return RouteNames.dashboard;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.legacyRecords,
        redirect: (context, state) =>
            state.uri.replace(path: RouteNames.transactions).toString(),
      ),
      // شاشة البداية والتهيئة
      GoRoute(
        path: RouteNames.onboarding,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const OnboardingScreen(),
      ),

      // شاشة الإعدادات
      GoRoute(
        path: RouteNames.settings,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),

      // شاشة التسجيل الصوتي الذكي (Script 03)
      GoRoute(
        path: RouteNames.voiceCapture,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            VoiceRouteLauncher(rootKey: _rootNavigatorKey),
      ),

      // تفاصيل الدين وسجل سداده (Script 04)
      GoRoute(
        path: RouteNames.debtDetails,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            DebtDetailsScreen(debtId: state.pathParameters['id'] ?? ''),
      ),

      // شاشات الفروع الأربعة مع شريط التنقل السفلي الدائم
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, navigators) => Stack(
          fit: StackFit.expand,
          children: [
            for (final (index, navigator) in navigators.indexed)
              Offstage(
                offstage: index != shell.currentIndex,
                child: TickerMode(
                  enabled: index == shell.currentIndex,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 1,
                      end: index == shell.currentIndex ? 1 : 0,
                    ),
                    duration: index == shell.currentIndex
                        ? AppMotion.of(context, AppMotion.fast)
                        : Duration.zero,
                    curve: AppMotion.curveEnter,
                    builder: (context, value, child) => Transform.translate(
                      offset: Offset(0, 5 * (1 - value)),
                      child: child,
                    ),
                    child: ExcludeFocus(
                      excluding: index != shell.currentIndex,
                      child: navigator,
                    ),
                  ),
                ),
              ),
          ],
        ),
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          // 0: الرئيسية
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.dashboard,
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),

          // 1: السجل
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.transactions,
                builder: (context, state) => const TransactionsScreen(),
              ),
            ],
          ),

          // 2: التقارير
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.reports,
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),

          // 3: أموالي
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.accounts,
                builder: (context, state) => const AccountsScreen(),
                routes: [
                  for (final section in MoneySection.values)
                    GoRoute(
                      path: section.path,
                      parentNavigatorKey: _rootNavigatorKey,
                      builder: (context, state) =>
                          AccountsScreen(section: section),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  ref.onDispose(refreshNotifier.dispose);
  return router;
});
