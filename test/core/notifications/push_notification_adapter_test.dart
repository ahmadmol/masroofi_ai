import 'dart:async';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/notifications/local_notification_service.dart';
import 'package:masroofi_ai/core/notifications/notification_item.dart';
import 'package:masroofi_ai/core/notifications/push_notification_adapter.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class FakePushNotificationAdapter implements PushNotificationAdapter {
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _openedController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _tokenController =
      StreamController<String>.broadcast();

  bool initialized = false;
  bool tokenDeleted = false;
  String? mockToken = 'mock_fcm_token_12345';

  @override
  bool get isAvailable => true;

  @override
  String get providerName => 'Fake Push Notification Adapter';

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<String?> getToken() async => mockToken;

  @override
  Future<void> deleteToken() async {
    tokenDeleted = true;
    mockToken = null;
  }

  @override
  Stream<Map<String, dynamic>> get onMessageReceived =>
      _messageController.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      _openedController.stream;

  @override
  Stream<String> get onTokenRefresh => _tokenController.stream;

  void emitMessage(Map<String, dynamic> message) {
    _messageController.add(message);
  }

  void dispose() {
    _messageController.close();
    _openedController.close();
    _tokenController.close();
  }
}

class FakeSettingsRepository implements AppSettingsRepository {
  AppSettings savedSettings = AppSettings.defaultSettings;

  @override
  Future<AppSettings> loadSettings() async => savedSettings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    savedSettings = settings;
  }
}

class FirebaseCoreHost extends MockFirebaseApp {
  FirebaseCoreHost(this.initializing);

  final Completer<void> initializing;

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    await initializing.future;
    return [];
  }

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async => CoreInitializeResponse(
    name: appName,
    options: initializeAppRequest,
    pluginConstants: {},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PushNotificationAdapter & FCM Stream Integration Tests', () {
    test('NoopPushNotificationAdapter behaves safely offline', () async {
      const adapter = NoopPushNotificationAdapter();

      expect(adapter.isAvailable, isFalse);
      expect(adapter.providerName, contains('No-op'));
      expect(await adapter.getToken(), isNull);
      await expectLater(adapter.onMessageReceived, emitsDone);
      await expectLater(adapter.onMessageOpenedApp, emitsDone);
      await expectLater(adapter.onTokenRefresh, emitsDone);
      await adapter.initialize();
      await adapter.deleteToken();
    });

    test(
      'FirebasePushNotificationAdapter unconfigured behaves safely',
      () async {
        final adapter = FirebasePushNotificationAdapter(isConfigured: false);

        expect(adapter.isAvailable, isFalse);
        expect(await adapter.getToken(), isNull);
        adapter.dispose();
      },
    );

    test(
      'ReceivedPushNotificationsNotifier captures push message into NotificationItem',
      () async {
        final fakeAdapter = FakePushNotificationAdapter();

        final container = ProviderContainer(
          overrides: [
            pushNotificationAdapterProvider.overrideWithValue(fakeAdapter),
          ],
        );
        addTearDown(() {
          fakeAdapter.dispose();
          container.dispose();
        });

        // القائمة الأولية فارغة
        expect(container.read(receivedPushNotificationsProvider), isEmpty);

        // إرسال إشعار سحابي وهمي
        fakeAdapter.emitMessage({
          'messageId': 'msg_001',
          'title': 'تحديث مالي سحابي',
          'body': 'تم إصدار نشرة أسعار الصرف الجديدة',
          'data': {'type': 'rates_update'},
        });
        fakeAdapter.emitMessage({'messageId': 'msg_001'});

        // انتظار معالجة الحدث عبر Stream
        await pumpEventQueue();

        final list = container.read(receivedPushNotificationsProvider);
        expect(list.length, equals(1));
        expect(list.first.id, equals('msg_001'));
        expect(list.first.title, equals('تحديث مالي سحابي'));
        expect(list.first.body, equals('تم إصدار نشرة أسعار الصرف الجديدة'));
        expect(list.first.type, equals(NotificationType.systemNotice));
        expect(list.first.metadata['type'], equals('rates_update'));
      },
    );
  });

  group('Production adapter over Firebase plugin channels', () {
    const channel = MethodChannel('plugins.flutter.io/firebase_messaging');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late FakeSettingsRepository repository;
    late List<String> calls;
    late bool nativeAutoInit;
    late bool hasRegistration;
    late bool permissionGranted;
    late bool failRevocation;
    late Completer<void>? permissionPrompt;
    late Completer<void>? tokenRequest;
    late Completer<void> coreInitialization;

    setUp(() {
      coreInitialization = Completer<void>();
      TestFirebaseCoreHostApi.setUp(FirebaseCoreHost(coreInitialization));
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      repository = FakeSettingsRepository();
      calls = [];
      nativeAutoInit = false;
      hasRegistration = false;
      permissionGranted = true;
      failRevocation = false;
      permissionPrompt = null;
      tokenRequest = null;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'Messaging#startForegroundMessages' ||
            call.method == 'Messaging#stopForegroundMessages') {
          return null;
        }
        calls.add(call.method);
        switch (call.method) {
          case 'Messaging#setAutoInitEnabled':
            nativeAutoInit = call.arguments['enabled'] as bool;
            return {'isAutoInitEnabled': nativeAutoInit};
          case 'Messaging#requestPermission':
            await permissionPrompt?.future;
            return {'authorizationStatus': permissionGranted ? 1 : 0};
          case 'Messaging#getNotificationSettings':
            return {'authorizationStatus': permissionGranted ? 1 : 0};
          case 'Messaging#getToken':
            await tokenRequest?.future;
            hasRegistration = true;
            return {'token': 'synthetic_value_for_channel_test'};
          case 'Messaging#deleteToken':
            expect(nativeAutoInit, isFalse);
            if (failRevocation) {
              throw PlatformException(
                code: 'firebase_messaging',
                message: 'test failure',
              );
            }
            hasRegistration = false;
            return null;
          case 'Messaging#getInitialMessage':
            return null;
          default:
            fail('Unexpected channel call: ${call.method}');
        }
      });
    });

    tearDown(() {
      TestFirebaseCoreHostApi.setUp(null);
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    ProviderContainer createContainer() {
      final container = ProviderContainer(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Future<ProviderContainer> start() async {
      if (!coreInitialization.isCompleted) coreInitialization.complete();
      final container = createContainer();
      await container.read(settingsControllerProvider.future);
      await pumpEventQueue();
      return container;
    }

    if (appFlavor == 'qa') {
      test('QA settings never call Firebase Messaging', () async {
        final container = await start();
        expect(calls, isEmpty);

        final settings = container.read(settingsControllerProvider.notifier);
        await settings.updateFcmPushEnabled(true);
        expect(container.read(fcmStatusProvider), FcmStatus.unsupported);
        await settings.updateFcmPushEnabled(false);
        expect(calls, isEmpty);
      });
    }

    test(
      'fresh startup never requests permission or generates a token',
      () async {
        final container = createContainer();
        await container.read(settingsControllerProvider.future);
        await pumpEventQueue();
        expect(container.read(fcmStatusProvider), FcmStatus.pending);
        expect(calls, isEmpty);
        coreInitialization.complete();
        await pumpEventQueue();
        expect(container.read(fcmStatusProvider), FcmStatus.disabled);
        expect(calls, [
          'Messaging#setAutoInitEnabled',
          'Messaging#deleteToken',
        ]);
        expect(
          await container.read(pushNotificationAdapterProvider).getToken(),
          isNull,
        );
      },
    );

    test(
      'legacy native state is revoked on startup without saved consent',
      () async {
        nativeAutoInit = true;
        hasRegistration = true;
        final container = await start();
        expect(nativeAutoInit, isFalse);
        expect(hasRegistration, isFalse);
        expect(container.read(fcmStatusProvider), FcmStatus.disabled);
        expect(calls, [
          'Messaging#setAutoInitEnabled',
          'Messaging#deleteToken',
        ]);
      },
    );

    test('denied OS permission never creates a registration', () async {
      permissionGranted = false;
      final container = await start();
      await container
          .read(settingsControllerProvider.notifier)
          .updateFcmPushEnabled(true);
      expect(repository.savedSettings.fcmPushEnabled, isTrue);
      expect(container.read(fcmStatusProvider), FcmStatus.permissionDenied);
      expect(calls, contains('Messaging#requestPermission'));
      expect(calls, isNot(contains('Messaging#getToken')));
      expect(hasRegistration, isFalse);
    });

    test(
      'activation survives restart with consent and without an OS prompt',
      () async {
        final container = await start();
        await container
            .read(settingsControllerProvider.notifier)
            .updateFcmPushEnabled(true);
        expect(container.read(fcmStatusProvider), FcmStatus.enabled);
        expect(
          calls,
          containsAllInOrder([
            'Messaging#requestPermission',
            'Messaging#getToken',
          ]),
        );
        expect(hasRegistration, isTrue);
        expect(nativeAutoInit, isFalse);
        container.dispose();
        calls.clear();
        final restarted = await start();
        expect(restarted.read(fcmStatusProvider), FcmStatus.enabled);
        expect(
          calls,
          containsAllInOrder([
            'Messaging#getNotificationSettings',
            'Messaging#getToken',
          ]),
        );
        expect(calls, isNot(contains('Messaging#requestPermission')));
        final adapter = restarted.read(pushNotificationAdapterProvider);
        calls.clear();
        restarted.invalidate(pushNotificationAdapterProvider);
        expect(restarted.read(pushNotificationAdapterProvider), same(adapter));
        expect(calls, isEmpty);
      },
    );

    test('revocation errors are shown and retried after a restart', () async {
      final container = await start();
      final controller = container.read(settingsControllerProvider.notifier);
      await controller.updateFcmPushEnabled(true);
      failRevocation = true;
      await controller.updateFcmPushEnabled(false);
      expect(nativeAutoInit, isFalse);
      expect(repository.savedSettings.fcmPushEnabled, isFalse);
      expect(container.read(fcmStatusProvider), FcmStatus.revocationFailed);
      expect(hasRegistration, isTrue);
      expect(
        await container.read(pushNotificationAdapterProvider).getToken(),
        isNull,
      );
      failRevocation = false;
      container.dispose();
      calls.clear();
      final restarted = await start();
      expect(restarted.read(fcmStatusProvider), FcmStatus.disabled);
      expect(calls, ['Messaging#setAutoInitEnabled', 'Messaging#deleteToken']);
      expect(hasRegistration, isFalse);
    });

    test(
      'late delivery and token refresh cannot revive a revoked session',
      () async {
        final container = await start();
        final controller = container.read(settingsControllerProvider.notifier);
        container.read(receivedPushNotificationsProvider);
        await controller.updateFcmPushEnabled(true);

        Future<void> deliver(String method, Object arguments) async {
          await messenger.handlePlatformMessage(
            channel.name,
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );
          await pumpEventQueue();
        }

        const payload = {
          'messageId': 'qa-message',
          'data': <String, dynamic>{},
        };
        await deliver('Messaging#onMessage', payload);
        await deliver('Messaging#onMessageOpenedApp', payload);
        expect(container.read(receivedPushNotificationsProvider), hasLength(1));

        await controller.updateFcmPushEnabled(false);
        calls.clear();
        await deliver('Messaging#onMessage', payload);
        await deliver('Messaging#onMessageOpenedApp', payload);
        await deliver('Messaging#onTokenRefresh', 'synthetic_late_refresh');
        expect(container.read(receivedPushNotificationsProvider), isEmpty);
        expect(
          await container.read(pushNotificationAdapterProvider).getToken(),
          isNull,
        );
        expect(calls, isEmpty);
        expect(nativeAutoInit, isFalse);
      },
    );

    test(
      'revocation finishes while an earlier permission prompt is open',
      () async {
        final container = await start();
        final controller = container.read(settingsControllerProvider.notifier);
        permissionPrompt = Completer<void>();
        final activation = controller.updateFcmPushEnabled(true);
        await pumpEventQueue();
        expect(calls, contains('Messaging#requestPermission'));
        await controller.updateFcmPushEnabled(false);
        expect(container.read(fcmStatusProvider), FcmStatus.disabled);
        permissionPrompt!.complete();
        await activation;
        expect(calls, isNot(contains('Messaging#getToken')));
      },
    );

    test(
      'in-flight token creation is deleted after revocation or disposal',
      () async {
        final adapter = FirebasePushNotificationAdapter(isConfigured: true);
        tokenRequest = Completer<void>();
        final activation = adapter.initialize();
        await pumpEventQueue();
        expect(calls, contains('Messaging#getToken'));

        adapter.dispose();
        final replacement = FirebasePushNotificationAdapter(isConfigured: true);
        addTearDown(replacement.dispose);
        final revocation = replacement.deleteToken();
        tokenRequest!.complete();
        await activation;
        await revocation;
        expect(
          calls,
          containsAllInOrder(['Messaging#getToken', 'Messaging#deleteToken']),
        );
        expect(hasRegistration, isFalse);
        expect(await adapter.getToken(), isNull);
        expect(calls, isNot(contains('Messaging#getInitialMessage')));
      },
    );
  });
}
