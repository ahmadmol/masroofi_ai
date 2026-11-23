import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../firebase_options.dart';

final firebasePushNotificationAdapterProvider =
    Provider<FirebasePushNotificationAdapter>((ref) {
      final adapter = FirebasePushNotificationAdapter(
        isConfigured:
            appFlavor != 'qa' &&
            !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android,
      );
      ref.onDispose(adapter.dispose);
      return adapter;
    });

class FcmPermissionDenied implements Exception {
  const FcmPermissionDenied();
}

/// واجهة مهايئ الإشعارات السحابية (Push Notification Adapter)
///
/// تتيح للتطبيق العمل محلياً 100% دون خوادم (Offline-First)،
/// مع إمكانية تفعيل Firebase Cloud Messaging اختيارياً وفق رغبة وموافقة المستخدم.
abstract class PushNotificationAdapter {
  Future<void> initialize();
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<Map<String, dynamic>> get onMessageReceived;
  Stream<Map<String, dynamic>> get onMessageOpenedApp;
  Stream<String> get onTokenRefresh;
  bool get isAvailable;
  String get providerName;
}

/// مهايئ افتراضي آمن يعمل دون إنترنت (No-op Safe Adapter)
///
/// يضمن عدم انهيار التطبيق عند غياب الاتصال أو عدم تفعيل الإشعارات السحابية،
/// ويحفظ الخصوصية الصارمة بعدم إرسال أي بايت لخوادم خارجية.
class NoopPushNotificationAdapter implements PushNotificationAdapter {
  const NoopPushNotificationAdapter();

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> getToken() async => null;

  @override
  Future<void> deleteToken() async {}

  @override
  Stream<Map<String, dynamic>> get onMessageReceived => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => const Stream.empty();

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  bool get isAvailable => false;

  @override
  String get providerName => 'Local Offline (No-op)';
}

/// Uses manual token registration so Android auto-init stays off across restarts.
class FirebasePushNotificationAdapter implements PushNotificationAdapter {
  FirebasePushNotificationAdapter({this.isConfigured = false});

  final bool isConfigured;

  // Firebase Messaging is process-wide. Finish any in-flight SDK mutation
  // before another adapter instance can enable or revoke registration.
  static Future<void> _nativeOperations = Future<void>.value();

  final _messageReceivedController =
      StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final _messageOpenedController =
      StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final _tokenRefreshController = StreamController<String>.broadcast(
    sync: true,
  );

  Future<NotificationSettings>? _permissionRequest;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<String>? _tokenRefreshSub;
  String? _cachedToken;
  int _revision = 0;
  bool _disposed = false;

  @override
  Future<void> initialize({
    Future<void>? savedConsent,
    bool requestPermission = true,
  }) async {
    final revision = _invalidateRegistration();
    if (!isConfigured || _disposed) return;

    await savedConsent;
    if (!_isCurrent(revision)) return;

    await _runNative(() async {
      if (!_isCurrent(revision)) return;
      final messaging = await _messaging();
      await _disableAutoInit(messaging);
    });
    if (!_isCurrent(revision)) return;

    final messaging = FirebaseMessaging.instance;
    // Keep the OS prompt outside the native mutation queue so revocation can
    // finish while the prompt is open.
    final permission = requestPermission
        ? await _requestPermission(messaging)
        : await messaging.getNotificationSettings();
    if (!_isCurrent(revision)) return;

    await _runNative(() async {
      if (!_isCurrent(revision)) return;
      if (permission.authorizationStatus != AuthorizationStatus.authorized) {
        await _deleteRegistration(messaging);
        throw const FcmPermissionDenied();
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (!_isCurrent(revision)) return;
      if (token == null || token.isEmpty) {
        throw StateError('FCM registration returned no token');
      }

      final initialMessage = await messaging.getInitialMessage();
      if (!_isCurrent(revision)) return;

      _storeToken(token);
      _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
        if (_isCurrent(revision)) {
          _messageReceivedController.add(_remoteMessageToMap(message));
        }
      });
      _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        if (_isCurrent(revision)) {
          _messageOpenedController.add(_remoteMessageToMap(message));
        }
      });
      // ignore: deprecated_member_use
      _tokenRefreshSub = messaging.onTokenRefresh.listen((token) {
        if (_isCurrent(revision)) {
          _storeToken(token);
          _tokenRefreshController.add(token);
        }
      });
      if (initialMessage != null) {
        _messageOpenedController.add(_remoteMessageToMap(initialMessage));
      }
    });
  }

  Future<NotificationSettings> _requestPermission(FirebaseMessaging messaging) {
    return _permissionRequest ??= messaging.requestPermission().whenComplete(
      () {
        _permissionRequest = null;
      },
    );
  }

  static Future<FirebaseMessaging> _messaging() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    return FirebaseMessaging.instance;
  }

  static Future<void> _disableAutoInit(FirebaseMessaging messaging) async {
    await messaging.setAutoInitEnabled(false);
    if (messaging.isAutoInitEnabled) {
      throw StateError('FCM auto-init is still enabled');
    }
  }

  static Future<void> _deleteRegistration(FirebaseMessaging messaging) async {
    // This app uses registration tokens for Firebase Console test messages.
    // deleteToken revokes that registration. unregister is for FID mode.
    // ignore: deprecated_member_use
    await messaging.deleteToken();
  }

  static Future<void> _runNative(Future<void> Function() operation) {
    final result = _nativeOperations.then((_) => operation());
    _nativeOperations = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  @override
  Future<void> deleteToken() {
    _invalidateRegistration();
    if (!isConfigured) return Future<void>.value();
    return _runNative(() async {
      final messaging = await _messaging();
      await _disableAutoInit(messaging);
      await _deleteRegistration(messaging);
    });
  }

  @override
  Future<String?> getToken() async => _cachedToken;

  void _storeToken(String token) {
    _cachedToken = token;
  }

  int _invalidateRegistration() {
    _cachedToken = null;
    unawaited(_foregroundSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    unawaited(_tokenRefreshSub?.cancel());
    _foregroundSub = null;
    _openedAppSub = null;
    _tokenRefreshSub = null;
    return ++_revision;
  }

  bool _isCurrent(int revision) => !_disposed && revision == _revision;

  @override
  Stream<Map<String, dynamic>> get onMessageReceived =>
      _messageReceivedController.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      _messageOpenedController.stream;

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  @override
  bool get isAvailable => isConfigured;

  @override
  String get providerName => 'Firebase Cloud Messaging (FCM)';

  static Map<String, dynamic> _remoteMessageToMap(RemoteMessage message) => {
    'messageId': message.messageId,
    'title': message.notification?.title ?? message.data['title'],
    'body': message.notification?.body ?? message.data['body'],
    'data': message.data,
    'sentTime': message.sentTime?.toIso8601String(),
    'category': message.category,
  };

  void dispose() {
    _disposed = true;
    _invalidateRegistration();
    unawaited(_messageReceivedController.close());
    unawaited(_messageOpenedController.close());
    unawaited(_tokenRefreshController.close());
  }
}
