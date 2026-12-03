import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// جسر نقاط الإدخال الصوتي من خارج التطبيق (ويدجت الشاشة الرئيسية،
/// بلاطة الإعدادات السريعة، واختصار المشغّل) عبر القناة `masroofi/home_entry`.
///
/// كل الدوال تتجاهل [PlatformException] و[MissingPluginException] (وغياب
/// الـ binding في اختبارات Dart الصرفة) بهدوء فتعيد null/false، حتى لا تنهار
/// الاختبارات أو المنصات غير أندرويد.
class HomeEntryBridge {
  /// قيمة الإجراء الوحيدة المدعومة حاليًا: فتح التسجيل الصوتي.
  static const String voiceAction = 'voice';

  static const MethodChannel _channel = MethodChannel('masroofi/home_entry');

  final StreamController<String> _actions = StreamController<String>.broadcast();
  bool _handlerAttached = false;

  /// إجراءات تصل أثناء عمل التطبيق (مثلًا الضغط على زر الميكروفون في الويدجت
  /// والتطبيق مفتوح في الخلفية). القيمة حاليًا دائمًا [voiceAction].
  Stream<String> get actions {
    _attachHandler();
    return _actions.stream;
  }

  void _attachHandler() {
    if (_handlerAttached) return;
    try {
      _channel.setMethodCallHandler(_handleCall);
      _handlerAttached = true;
    } on FlutterError {
      // لا يوجد binding (اختبار Dart صرف): لا مصدر للإجراءات.
    }
  }

  Future<Object?> _handleCall(MethodCall call) async {
    if (call.method == 'onAction') {
      final action = call.arguments;
      if (action is String && !_actions.isClosed) _actions.add(action);
      return null;
    }
    throw MissingPluginException('غير مدعوم: ${call.method}');
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } on FlutterError {
      return null;
    }
  }

  /// يعيد "voice" إن فُتح التطبيق من نقطة إدخال صوتية ولم يُستهلك الإجراء بعد،
  /// وإلا null. الاستدعاء يستهلك الإجراء (لا يعود مرتين).
  ///
  /// يربط أيضًا معالج [actions] حتى لا تضيع الإجراءات اللاحقة.
  Future<String?> consumeInitialAction() {
    _attachHandler();
    return _invoke<String>('consumeInitialAction');
  }

  /// يحدّث أرقام الويدجت (نصوص منسّقة مسبقًا في Dart) ويعيد رسم كل نسخه.
  Future<void> updateWidget({
    required String todaySpent,
    required String remaining,
  }) async {
    await _invoke<void>('updateWidget', <String, String>{
      'todaySpent': todaySpent,
      'remaining': remaining,
    });
  }

  /// يفعّل/يعطّل الويدجت والبلاطة والاختصار معًا.
  Future<void> setEntryPointsEnabled(bool enabled) async {
    await _invoke<void>('setEntryPointsEnabled', enabled);
  }

  /// هل نقاط الإدخال الصوتي مفعّلة؟ (false خارج أندرويد).
  Future<bool> areEntryPointsEnabled() async =>
      await _invoke<bool>('areEntryPointsEnabled') ?? false;

  /// يطلب من المشغّل تثبيت الويدجت على الشاشة الرئيسية (Android 8+).
  /// يعيد true إن عُرض طلب التثبيت على المستخدم.
  Future<bool> requestPinWidget() async =>
      await _invoke<bool>('requestPinWidget') ?? false;

  /// يفصل معالج القناة ويغلق مجرى الإجراءات.
  void dispose() {
    if (_handlerAttached) {
      try {
        _channel.setMethodCallHandler(null);
      } on FlutterError {
        // تجاهل.
      }
      _handlerAttached = false;
    }
    _actions.close();
  }
}

/// مزوّد الجسر؛ يُغلق تلقائيًا عند التخلص من الحاوية.
final homeEntryBridgeProvider = Provider<HomeEntryBridge>((ref) {
  final bridge = HomeEntryBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});
