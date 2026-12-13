import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/design_system/components/app_navigation_bar.dart';
import '../core/platform/home_entry_bridge.dart';
import '../features/cloud_backup/cloud_screen.dart';
import '../features/voice_capture/presentation/voice_capture_sheet.dart';
import '../features/widgets_sync/home_widget_sync.dart';

/// الهيكل الرئيسي: الفروع الأربعة + شريط التنقل العائم + زر الصوت.
///
/// يستمع أيضاً لأوامر الإدخال الصوتي القادمة من خارج التطبيق
/// (أداة الشاشة الرئيسية، بلاطة الإعدادات السريعة، اختصار الأيقونة).
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _actions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final bridge = ref.read(homeEntryBridgeProvider);
    _actions = bridge.actions.listen(_handleAction);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final initial = await bridge.consumeInitialAction();
      if (initial != null) _handleAction(initial);
      if (mounted) await CloudScreen.checkLink(context);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(CloudScreen.checkLink(context));
    }
  }

  void _handleAction(String action) {
    if (!mounted) return;
    if (action == 'voice') {
      widget.navigationShell.goBranch(0);
      showVoiceCaptureSheet(context);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actions?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(homeWidgetSyncProvider);
    final shell = widget.navigationShell;
    final showNavigation = ModalRoute.isCurrentOf(context) ?? true;
    return Scaffold(
      body: shell,
      // Keep the Compose platform view alive while a root sheet covers it.
      bottomNavigationBar: Visibility(
        visible: showNavigation,
        maintainState: true,
        child: AppNavigationBar(
          currentIndex: shell.currentIndex,
          onTabSelected: (index) => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
          onVoiceTap: () => showVoiceCaptureSheet(context),
          onVoiceLongPress: () =>
              showVoiceCaptureSheet(context, startWithText: true),
        ),
      ),
    );
  }
}

/// مسار `/voice-capture`: يعود للرئيسية ويفتح بطاقة الصوت.
class VoiceRouteLauncher extends StatefulWidget {
  const VoiceRouteLauncher({super.key, required this.rootKey});
  final GlobalKey<NavigatorState> rootKey;

  @override
  State<VoiceRouteLauncher> createState() => _VoiceRouteLauncherState();
}

class _VoiceRouteLauncherState extends State<VoiceRouteLauncher> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/');
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = widget.rootKey.currentContext;
        if (ctx != null) showVoiceCaptureSheet(ctx);
      });
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}
