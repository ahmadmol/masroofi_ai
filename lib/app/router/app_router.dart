import '../../features/voice_capture/presentation/voice_drafts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/design_system/components/app_navigation_bar.dart';
import '../../features/accounts/presentation/accounts_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/transactions/presentation/transactions_screen.dart';
import '../../features/voice_capture/presentation/voice_capture_screen.dart';
import '../../features/voice_capture/presentation/voice_capture_sheet.dart';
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
        builder: (context, state) => const VoiceCaptureScreen(),
      ),

      // تفاصيل الدين وسجل سداده (Script 04)
      GoRoute(
        path: RouteNames.debtDetails,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            DebtDetailsScreen(debtId: state.pathParameters['id'] ?? ''),
      ),

      // شاشات الفروع الأربعة مع شريط التنقل السفلي الدائم
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return Scaffold(
            body: Consumer(
              builder: (context, ref, child) {
                ref.watch(voiceDraftsProvider);
                return child!;
              },
              child: navigationShell,
            ),
            bottomNavigationBar: AppNavigationBar(
              currentIndex: navigationShell.currentIndex,
              onTabSelected: (index) {
                navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                );
              },
              onVoiceTap: () => showVoiceCaptureSheet(context),
            ),
          );
        },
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
