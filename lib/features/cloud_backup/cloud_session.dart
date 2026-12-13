import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'cloud_archive.dart';
import 'supabase_api.dart';

typedef CloudStatus = ({
  String? email,
  bool recovery,
  bool enrolled,
  bool automatic,
  bool unmetered,
  String? last,
  String? warning,
  bool rollback,
  bool canSchedule,
});

class CloudSession {
  CloudSession._(this._state, this.api);
  static const channel = MethodChannel('masroofi/cloud');
  final JsonMap _state;
  final SupabaseApi api;

  static Future<bool> flag(String method) async {
    try {
      return await channel.invokeMethod<bool>(method) == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<T> run<T>(
    Future<T> Function(CloudSession) action, {
    http.Client? client,
  }) async {
    final config = await channel.invokeListMethod<String>('acquire');
    if (config == null) {
      throw const CloudFailure(
        'الخدمة غير متاحة أو هناك عملية جارية. حاول لاحقاً.',
        retry: true,
      );
    }
    final connection = client ?? http.Client();
    try {
      final raw = await channel.invokeMethod<String>('read');
      final state = jsonDecode(raw!) as JsonMap;
      return await action(
        CloudSession._(
          state,
          SupabaseApi(config.first, config.last, connection),
        ),
      );
    } finally {
      if (client == null) connection.close();
      await channel.invokeMethod<void>('release');
    }
  }

  Future<void> _save() =>
      channel.invokeMethod<void>('write', jsonEncode(_state));
  String get uid => _state['uid'] ?? (throw SupabaseApi.expired);
  String get key =>
      _state['key'] ??
      (throw const CloudFailure('أدخل مفتاح الاستعادة أولاً.'));
  bool get automatic => _state['automatic'] == true;
  String? get lastName => _state['name'];
  String? get digest => _state['digest'];

  CloudStatus status({bool rollback = false}) => (
    email: _state['email'] as String?,
    recovery: _state['recovery'] == true,
    enrolled: _state['key'] != null,
    automatic: automatic,
    unmetered: _state['unmetered'] != false,
    last: _state['last'] as String?,
    warning: _state['warning'] as String?,
    rollback: rollback,
    canSchedule: lastName != null && _state['key'] != null,
  );

  int get _now => DateTime.now().millisecondsSinceEpoch ~/ 1000;

  Future<void> _accept(
    JsonMap data, {
    bool refresh = false,
    bool recovery = false,
  }) async {
    final owner = SupabaseApi.owner(data);
    if (refresh && uid != owner) throw SupabaseApi.expired;
    if (data['refresh_token'] is! String ||
        data['access_token'] is! String ||
        data['user']['email'] is! String) {
      throw SupabaseApi.expired;
    }
    if (!refresh) {
      _state.clear();
      _state['recovery'] = recovery;
    }
    _state.addAll({
      'uid': owner,
      'email': data['user']['email'],
      'access': data['access_token'],
      'refresh': data['refresh_token'],
      'expires': _now + (data['expires_in'] as int? ?? 3600),
    });
    await _save();
  }

  Future<String> token({bool allowRecovery = false}) async {
    if (_state['uid'] == null ||
        (!allowRecovery && _state['recovery'] == true)) {
      throw SupabaseApi.expired;
    }
    if ((_state['expires'] as int? ?? 0) <= _now + 120) {
      await _accept(
        await api.grant('refresh_token', {'refresh_token': _state['refresh']}),
        refresh: true,
      );
    }
    return _state['access'];
  }

  void _guestOnly() {
    if (_state['uid'] != null) {
      throw const CloudFailure('سجّل الخروج قبل تغيير الحساب.');
    }
  }

  Future<void> login(String email, String password) async {
    _guestOnly();
    await _accept(
      await api.grant('password', {'email': email, 'password': password}),
    );
  }

  static Future<bool> googleEnabled() async {
    final config = await channel.invokeListMethod<String>('config');
    if (config == null) return false;
    final client = http.Client();
    try {
      final api = SupabaseApi(config.first, config.last, client);
      final data = await api
          .auth('settings', verb: 'GET')
          .timeout(const Duration(seconds: 5));
      return data['external']?['google'] == true;
    } finally {
      client.close();
    }
  }

  Future<void> start(String flow, {String? email, String? password}) async {
    _guestOnly();
    final verifier = randomCode(48);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final fields = {
      'code_challenge': challenge,
      'code_challenge_method': 's256',
    };
    const redirect = {'redirect_to': SupabaseApi.redirect};
    _state.addAll({'verifier': verifier, 'flow': flow, 'until': _now + 3600});
    await _save();
    if (flow == 'google') {
      final uri = api.endpoint('auth/v1/authorize', {
        'provider': 'google',
        ...redirect,
        ...fields,
      });
      await channel.invokeMethod<void>('google', uri.toString());
      return;
    }
    final data = await api.auth(
      flow,
      query: redirect,
      body: {
        'email': email,
        if (flow == 'signup') 'password': password,
        ...fields,
      },
    );
    if (flow == 'signup' && data['access_token'] != null) await _accept(data);
  }

  Future<void> callback() async {
    final code = await channel.invokeMethod<String>('callback');
    if (code == null) return;
    _guestOnly();
    if (_state['verifier'] == null || (_state['until'] as int? ?? 0) < _now) {
      throw const CloudFailure('اطلب رابطاً جديداً وافتحه على الجهاز نفسه.');
    }
    final data = await api.grant('pkce', {
      'auth_code': code,
      'code_verifier': _state['verifier'],
    });
    await _accept(data, recovery: _state['flow'] == 'recover');
  }

  Future<void> changePassword(String password) async {
    await api.auth(
      'user',
      verb: 'PUT',
      token: await token(allowRecovery: true),
      body: {'password': password},
    );
    _state['recovery'] = false;
    await _save();
  }

  Future<bool> logout() async {
    var serverConfirmed = false;
    try {
      await api.auth(
        'logout',
        query: {'scope': 'local'},
        token: await token(allowRecovery: true),
      );
      serverConfirmed = true;
    } catch (_) {
      // Offline sign out still removes the session and encryption key here.
    } finally {
      _state.clear();
      await _save();
      await channel.invokeMethod<void>('schedule');
    }
    return serverConfirmed;
  }

  Future<void> enroll(String recoveryKey) async {
    _state['key'] = recoveryKey;
    await _save();
  }

  Future<void> setSchedule(bool enabled, bool unmetered) async {
    if (enabled && !status().canSchedule) {
      throw const CloudFailure('أنشئ أول نسخة يدوياً قبل تفعيل الجدولة.');
    }
    // No orphaned job can upload until consent is stored. A worker racing this
    // transaction cannot acquire the same lease.
    if (enabled) await channel.invokeMethod<void>('schedule', unmetered);
    _state.addAll({'automatic': enabled, 'unmetered': unmetered});
    await _save();
    if (!enabled) await channel.invokeMethod<void>('schedule');
  }

  Future<void> verified(String name, String hash) async {
    _state.addAll({
      'name': name,
      'digest': hash,
      'last': DateTime.now().toUtc().toIso8601String(),
    });
    _state.remove('warning');
    await _save();
  }

  Future<void> warn(String? message) async {
    _state['warning'] = message;
    await _save();
  }

  Future<void> restoring() async {
    _state.remove('digest');
    _state.remove('name');
    _state.remove('last');
    _state['warning'] =
        'تحقّق من اكتمال الاستعادة قبل إعادة تفعيل النسخ. نقطة التراجع متاحة.';
    await setSchedule(false, true);
  }
}
