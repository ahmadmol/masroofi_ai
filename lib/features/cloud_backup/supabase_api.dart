import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import 'cloud_archive.dart';

typedef JsonMap = Map<String, dynamic>;
typedef RemoteCopy = ({String name, DateTime time, int bytes});

final _uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

class SupabaseApi {
  SupabaseApi(this.url, this.publicKey, this.client);
  final String url;
  final String publicKey;
  final http.Client client;

  static const redirect = 'com.masroofi.backup://auth.masroofi.app/callback';
  static const bucket = 'masroofi-backups';
  static const offline = CloudFailure(
    'تعذّر الاتصال بالسحابة. تحقّق من الإنترنت وحاول مجدداً.',
    retry: true,
  );
  static const expired = CloudFailure(
    'انتهت صلاحية الجلسة. سجّل الخروج ثم ادخل من جديد.',
  );

  Uri endpoint(String path, [Map<String, String>? query]) =>
      Uri.parse('$url/$path').replace(queryParameters: query);

  Future<Uint8List> request(
    String verb,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? token,
    bool download = false,
  }) async {
    final req = http.Request(verb, endpoint(path, query))
      ..followRedirects = false;
    req.headers['apikey'] = publicKey;
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body is Uint8List) {
      req.headers['Content-Type'] = 'application/octet-stream';
      req.bodyBytes = body;
    } else if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(body));
    }
    try {
      final response = await client
          .send(req)
          .timeout(const Duration(seconds: 90));
      final max = download ? maxCloudBytes : 1048576;
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 30),
      )) {
        if (buffer.length + chunk.length > max) throw invalidArchive;
        buffer.add(chunk);
      }
      final bytes = buffer.takeBytes();
      if (response.statusCode >= 200 && response.statusCode < 300) return bytes;
      if (response.statusCode >= 500 || response.statusCode == 408) {
        throw offline;
      }
      if (response.statusCode == 429) {
        throw const CloudFailure(
          'تم تجاوز حدّ الطلبات. انتظر قليلاً ثم حاول مجدداً.',
          retry: true,
        );
      }
      if (query?['grant_type'] == 'refresh_token' ||
          (token != null && response.statusCode == 401)) {
        throw expired;
      }
      if (path.startsWith('auth/')) {
        String? code;
        try {
          code = jsonDecode(utf8.decode(bytes))['error_code'];
        } catch (_) {}
        throw CloudFailure(switch (code) {
          'email_not_confirmed' =>
            'أكّد بريدك من رسالة التفعيل ثم سجّل الدخول.',
          'email_address_not_authorized' =>
            'خدمة البريد لم تُفعّل بعد لهذا العنوان.',
          'weak_password' => 'اختر كلمة مرور أقوى.',
          'same_password' => 'اختر كلمة مرور مختلفة عن السابقة.',
          'invalid_credentials' => 'تحقّق من البريد وكلمة المرور.',
          _ => 'تعذّرت المصادقة. تحقّق من بياناتك أو اطلب رابطاً جديداً.',
        });
      }
      throw const CloudFailure('تعذّر الوصول إلى النسخة الخاصة بهذا الحساب.');
    } on http.ClientException {
      throw offline;
    } on IOException {
      throw offline;
    } on TimeoutException {
      throw offline;
    }
  }

  Future<JsonMap> auth(
    String path, {
    JsonMap? body,
    Map<String, String>? query,
    String? token,
    String verb = 'POST',
  }) async {
    final bytes = await request(
      verb,
      'auth/v1/$path',
      body: body,
      query: query,
      token: token,
    );
    return bytes.isEmpty ? {} : jsonDecode(utf8.decode(bytes)) as JsonMap;
  }

  Future<JsonMap> grant(String type, JsonMap body) =>
      auth('token', query: {'grant_type': type}, body: body);

  static String owner(JsonMap session) {
    final uid = session['user']?['id'];
    if (uid is! String ||
        !_uuidPattern.hasMatch(uid) ||
        session['user']['is_anonymous'] == true) {
      throw expired;
    }
    return uid;
  }

  static bool validName(String name) =>
      name.endsWith('.mbak') &&
      _uuidPattern.hasMatch(name.substring(0, name.length - 5));

  Future<List<RemoteCopy>> list(String token, String uid) async {
    final bytes = await request(
      'POST',
      'storage/v1/object/list/$bucket',
      token: token,
      body: {
        'prefix': '$uid/',
        'limit': 100,
        'offset': 0,
        'sortBy': {'column': 'created_at', 'order': 'desc'},
      },
    );
    final rows = jsonDecode(utf8.decode(bytes)) as List;
    return rows
        .where((r) => validName(r['name']))
        .map(
          (r) => (
            name: r['name'] as String,
            time: DateTime.parse(r['created_at']),
            bytes: (r['metadata']?['size'] as int?) ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.time.compareTo(a.time));
  }

  Future<Uint8List> get(String token, String uid, String name) {
    if (!validName(name)) throw invalidArchive;
    return request(
      'GET',
      'storage/v1/object/authenticated/$bucket/$uid/$name',
      token: token,
      download: true,
    );
  }

  Future<String> upload(String token, String uid, Uint8List data) async {
    if (data.length > maxCloudBytes) {
      throw const CloudFailure('حجم النسخة يتجاوز 50 ميغابايت.');
    }
    final name = '${const Uuid().v4()}.mbak';
    await request(
      'POST',
      'storage/v1/object/$bucket/$uid/$name',
      token: token,
      body: data,
    );
    final check = await get(token, uid, name);
    if (sha256.convert(check) != sha256.convert(data)) {
      throw const CloudFailure(
        'تعذّر التحقق من النسخة المرفوعة. احتفظنا بالنسخ السابقة.',
      );
    }
    return name;
  }

  Future<void> prune(String token, String uid, String verified) async {
    final copies = await list(token, uid);
    if (copies.isEmpty || copies.first.name != verified || copies.length <= 7) {
      return;
    }
    await request(
      'DELETE',
      'storage/v1/object/$bucket',
      token: token,
      body: {'prefixes': copies.skip(7).map((c) => '$uid/${c.name}').toList()},
    );
  }
}
