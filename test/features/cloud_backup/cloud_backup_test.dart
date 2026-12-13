import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:masroofi_ai/core/ledger/ledger_event_types.dart';
import 'package:masroofi_ai/core/security/authenticated_cipher.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/local_event_store.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/features/cloud_backup/cloud_archive.dart';
import 'package:masroofi_ai/features/cloud_backup/cloud_backup.dart';
import 'package:masroofi_ai/features/cloud_backup/cloud_screen.dart';
import 'package:masroofi_ai/features/cloud_backup/cloud_session.dart';
import 'package:masroofi_ai/features/cloud_backup/supabase_api.dart';
import 'package:masroofi_ai/features/savings_circles/data/savings_circles_repository.dart';
import 'package:masroofi_ai/features/savings_circles/domain/savings_circle.dart';
import 'package:uuid/uuid.dart';

const owner = '9813dc6a-d702-400b-a3d5-02b6152375b9';
const other = '09bcb796-9077-4317-a573-38c1befb3bce';
const email = 'user@example.test';

class FailingCircles implements SavingsCirclesRepository {
  FailingCircles(this.saved);
  List<SavingsCircle> saved;
  bool fail = true;
  @override
  Future<List<SavingsCircle>> loadAll() async => saved;
  @override
  Future<void> saveAll(List<SavingsCircle> value) async {
    if (fail) {
      fail = false;
      throw const FileSystemException('test write failure');
    }
    saved = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory base;
  late CloudLocalData local;
  late String key;
  late Map<String, dynamic> vault;
  late List<Object?> schedules;
  late Map<String, Uint8List> files;
  late List<http.Request> requests;
  late MockClient client;
  late String? callback;
  late bool corrupt, offline, locked;
  late String loginId;

  Future<void> account(String name) async {
    await local.store.append(
      eventType: LedgerEventTypes.accountCreated,
      payload: {
        'accountId': name,
        'name': name,
        'type': 'cash',
        'currencyCode': 'USD',
        'isPrimary': false,
        'openingBalanceQirsh': 1250,
      },
    );
  }

  final circle = SavingsCircle(
    id: 'c1',
    name: 'جمعية',
    monthlyShareQirsh: 500,
    membersCount: 4,
    myTurnIndex: 2,
    startMonth: DateTime(2026, 1),
  );

  Future<T> use<T>(Future<T> Function(CloudBackup) fn) =>
      CloudSession.run((s) => fn(CloudBackup(s, local)), client: client);

  Future<void> enroll() async {
    await use((b) => b.session.login(email, 'test-pass'));
    await use((b) => b.enroll(key, first: true));
  }

  setUp(() async {
    base = await Directory.systemTemp.createTemp('masroofi_cloud_test_');
    final dirs = AppDirectories(overrideBaseDir: base);
    local = CloudLocalData(
      dirs,
      LocalEventStore(
        await dirs.getEventLogDir(),
        supportedEventTypes: LedgerEventTypes.supportedV1,
      ),
      LocalSavingsCirclesRepository(appDirectories: dirs),
    );
    await local.store.init();
    key = randomCode(24);
    vault = {};
    schedules = [];
    files = {};
    requests = [];
    corrupt = offline = locked = false;
    loginId = owner;
    callback = null;
    messenger.setMockMethodCallHandler(CloudSession.channel, (call) async {
      switch (call.method) {
        case 'available':
          return true;
        case 'config':
          return null;
        case 'pending':
          return callback != null;
        case 'callback':
          final val = callback;
          callback = null;
          return val;
        case 'acquire':
          if (locked) return null;
          locked = true;
          return ['https://example.test', 'public-test'];
        case 'read':
          return jsonEncode(vault);
        case 'write':
          vault = jsonDecode(call.arguments);
          return null;
        case 'release':
          locked = false;
          return null;
        case 'schedule':
          schedules.add(call.arguments);
          return null;
        default:
          throw StateError(call.method);
      }
    });
    client = MockClient((req) async {
      requests.add(req);
      if (offline) throw http.ClientException('unreachable');
      expect(req.headers['apikey'], 'public-test');
      final path = req.url.path;
      if (path.startsWith('/auth/v1/')) {
        if (path.endsWith('/token')) {
          return http.Response(
            jsonEncode({
              'user': {'id': loginId, 'email': email},
              'refresh_token': 'refresh',
              'access_token': 'access',
              'expires_in': 3600,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }
      expect(req.headers['authorization'], 'Bearer access');
      if (path.endsWith('list/masroofi-backups')) {
        expect(jsonDecode(req.body)['prefix'], '$owner/');
        final rows = files.entries.indexed
            .map(
              (entry) => {
                'name': entry.$2.key,
                'created_at': DateTime.utc(
                  2026,
                  1,
                  1,
                  0,
                  entry.$1,
                ).toIso8601String(),
                'metadata': {'size': entry.$2.value.length},
              },
            )
            .toList();
        return http.Response(jsonEncode(rows), 200);
      }
      if (req.method == 'DELETE') {
        for (final prefix in jsonDecode(req.body)['prefixes']) {
          expect(prefix, startsWith('$owner/'));
          files.remove(prefix.split('/').last);
        }
        return http.Response('[]', 200);
      }
      expect(path, contains('/masroofi-backups/$owner/'));
      final name = req.url.pathSegments.last;
      if (req.method == 'POST') {
        expect(req.headers['content-type'], 'application/octet-stream');
        expect(files.containsKey(name), isFalse);
        files[name] = req.bodyBytes;
        return http.Response('{}', 200);
      }
      expect(path, contains('/object/authenticated/'));
      return http.Response.bytes(corrupt ? [1, 2, 3] : files[name]!, 200);
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(CloudSession.channel, null);
    client.close();
    await local.store.dispose();
    await base.delete(recursive: true);
  });

  test(
    'guest does not connect or schedule, login does not change local data',
    () async {
      await account('local');
      expect(await runDailyBackup(), isTrue);
      expect(requests, isEmpty);
      await use((b) => b.session.login(email, 'test-pass'));
      expect(await use((b) => b.backup(background: true)), isFalse);
      expect(requests, hasLength(1));
      expect(schedules, isEmpty);
      expect(vault.toString(), isNot(contains('test-pass')));
      expect((await local.store.readAll()).single.payload['name'], 'local');
      await expectLater(
        use((b) => b.session.setSchedule(true, true)),
        throwsA(isA<CloudFailure>()),
      );
    },
  );

  test(
    'PKCE recovery uses the originating verifier once and gates storage',
    () async {
      await use((b) => b.session.start('recover', email: email));
      final verifier = vault['verifier'];
      expect(
        requests.single.url.queryParameters['redirect_to'],
        SupabaseApi.redirect,
      );
      expect(
        jsonDecode(requests.single.body)['code_challenge'],
        base64Url
            .encode(sha256.convert(ascii.encode(verifier)).bytes)
            .replaceAll('=', ''),
      );
      callback = 'test-auth-code';
      await use((b) => b.session.callback());
      expect(jsonDecode(requests.last.body)['code_verifier'], verifier);
      expect(vault.containsKey('verifier'), isFalse);
      await expectLater(use((b) => b.copies()), throwsA(isA<CloudFailure>()));
      await use((b) => b.session.changePassword('new-test-pass'));
      expect(requests.last.method, 'PUT');
      expect(vault['recovery'], false);
      expect(vault.toString(), isNot(contains('new-test-pass')));
    },
  );

  test(
    'registration sends challenge and needs confirmation, no silent session',
    () async {
      await use(
        (b) => b.session.start('signup', email: email, password: 'test-pass'),
      );
      expect(requests.single.url.path, '/auth/v1/signup');
      expect(vault['uid'], isNull);
      expect(vault.containsKey('key'), isFalse);
      vault['until'] = 0;
      callback = 'expired-link';
      await expectLater(
        use((b) => b.session.callback()),
        throwsA(isA<CloudFailure>()),
      );
      expect(requests, hasLength(1));
    },
  );

  test(
    'refresh cannot switch accounts and an offline logout clears all secrets',
    () async {
      await enroll();
      vault['expires'] = 0;
      loginId = other;
      await expectLater(use((b) => b.copies()), throwsA(isA<CloudFailure>()));
      expect(vault['uid'], owner);
      expect(requests.last.url.queryParameters['grant_type'], 'refresh_token');
      offline = true;
      expect(await use((b) => b.session.logout()), isFalse);
      expect(vault, isEmpty);
      expect(schedules.last, isNull);
      expect(locked, false);
    },
  );

  test(
    'archive includes ledger and circles only and rejects tampering or wrong user/key',
    () async {
      await account('wallet');
      await local.circles.saveAll([circle]);
      final settings = File(
        '${(await local.directories.getBaseStorageDir()).path}/settings.json',
      );
      await settings.writeAsString(
        '{"geminiApiKey":"secret-value","appLockPinHash":"private"}',
      );
      final current = await local.snapshot(owner);
      final bytes = await current.seal(key);
      expect(
        utf8.decode(bytes, allowMalformed: true),
        isNot(contains('wallet')),
      );
      final json =
          jsonDecode(
                utf8.decode(
                  AuthenticatedCipher.decrypt(package: bytes, password: key),
                ),
              )
              as JsonMap;
      expect(
        json.keys,
        unorderedEquals(['version', 'owner', 'events', 'circles']),
      );
      final decoded = await CloudArchive.open(bytes, owner, key);
      expect(decoded.events.single.payload['currencyCode'], 'USD');
      expect(decoded.circles.single.name, circle.name);
      expect(decoded.accounts, 1);
      await expectLater(
        CloudArchive.open(bytes, other, key),
        throwsA(isA<CloudFailure>()),
      );
      await expectLater(
        CloudArchive.open(bytes, owner, randomCode(24)),
        throwsA(isA<CloudFailure>()),
      );
      bytes.last ^= 1;
      await expectLater(
        CloudArchive.open(bytes, owner, key),
        throwsA(isA<CloudFailure>()),
      );
    },
  );

  test(
    'manual first copy, background change detection, offline retry and foreign head protection',
    () async {
      await enroll();
      await expectLater(use((b) => b.backup()), throwsA(isA<CloudFailure>()));
      expect(files, isEmpty);
      await account('first');
      expect(await use((b) => b.backup()), isTrue);
      await use((b) => b.session.setSchedule(true, true));
      expect(schedules.single, true);
      final requestCount = requests.length;
      expect(await use((b) => b.backup(background: true)), false);
      expect(requests, hasLength(requestCount));
      await local.circles.saveAll([circle]);
      offline = true;
      await expectLater(
        use((b) => b.backup(background: true)),
        throwsA(isA<CloudFailure>().having((e) => e.retry, 'retry', true)),
      );
      offline = false;
      expect(await use((b) => b.backup(background: true)), true);
      expect(files, hasLength(2));
      files['${const Uuid().v4()}.mbak'] = files.values.first;
      await account('second');
      await expectLater(
        use((b) => b.backup(background: true)),
        throwsA(isA<CloudFailure>()),
      );
      expect(files, hasLength(3));
    },
  );

  test(
    'verified upload retains seven and failed verification never prunes',
    () async {
      await enroll();
      await account('wallet');
      await use((b) => b.backup());
      final saved = files.values.first;
      for (var n = 0; n < 6; n++) {
        files['${const Uuid().v4()}.mbak'] = saved;
      }
      await use((b) => b.backup(confirmedHead: files.keys.last));
      expect(files, hasLength(7));
      final verified = vault['name'];
      corrupt = true;
      await expectLater(use((b) => b.backup()), throwsA(isA<CloudFailure>()));
      expect(vault['name'], verified);
      expect(files, hasLength(8));
      expect(requests.where((r) => r.method == 'DELETE'), hasLength(1));
    },
  );

  test(
    'new session must verify key, preview does not write, restore and rollback both data sets',
    () async {
      await enroll();
      await account('original');
      await local.circles.saveAll([circle]);
      await use((b) => b.backup());
      await use((b) => b.session.logout());
      await account('local');
      await local.circles.saveAll([]);
      await use((b) => b.session.login(email, 'test-pass'));
      await expectLater(
        use((b) => b.enroll(randomCode(24), first: false)),
        throwsA(isA<CloudFailure>()),
      );
      expect(vault['key'], isNull);
      await use((b) => b.enroll(key, first: false));
      final copy = (await use((b) => b.copies())).single;
      final preview = await use((b) => b.preview(copy));
      expect(local.store.count, 2);
      await use((b) => b.restore(preview));
      expect(vault['automatic'], false);
      expect((await local.store.readAll()).single.payload['name'], 'original');
      expect((await local.circles.loadAll()).single.name, circle.name);
      final undo = await use((b) => b.preview(null));
      expect(undo.accounts, 2);
      await use((b) => b.restore(undo));
      expect(local.store.count, 2);
      expect(await local.circles.loadAll(), isEmpty);
    },
  );

  test(
    'failed second write rolls back ledger, concurrent append blocks replacement',
    () async {
      await account('one');
      final old = await local.snapshot(owner);
      final after = CloudArchive(owner, [], [circle]);
      final faulty = CloudLocalData(
        local.directories,
        local.store,
        FailingCircles([]),
      );
      await expectLater(
        faulty.replace(old, after),
        throwsA(isA<FileSystemException>()),
      );
      expect(local.store.count, 1);
      await account('two');
      await expectLater(
        local.replace(old, after),
        throwsA(isA<StorageFailure>()),
      );
      expect(local.store.count, 2);
      expect(await local.circles.loadAll(), isEmpty);
    },
  );

  test('a damaged newest copy does not hide a valid previous backup', () async {
    await enroll();
    await account('initial');
    await use((b) => b.backup());
    final validName = files.keys.single;
    files['${const Uuid().v4()}.mbak'] = Uint8List(12);
    await use((b) => b.session.logout());
    await use((b) => b.session.login(email, 'test-pass'));
    await expectLater(
      use((b) => b.enroll(key, first: false)),
      throwsA(isA<CloudFailure>()),
    );
    await use((b) => b.enroll(key, first: false, verifyName: validName));
    expect(vault['key'], key);
    expect(vault['automatic'], isNot(true));
    expect(files.length, 2);
  });

  test('a failed undo preserves the original rollback point', () async {
    await account('before');
    final before = await local.snapshot(owner);
    await account('after');
    final after = await local.snapshot(owner);
    final file = await local.rollbackFile(owner);
    await file.writeAsBytes(await before.seal(key), flush: true);
    final faulty = CloudLocalData(
      local.directories,
      local.store,
      FailingCircles([]),
    );
    await expectLater(
      faulty.replaceSafely(after, before, key),
      throwsA(isA<FileSystemException>()),
    );
    final retained = await CloudArchive.open(
      await file.readAsBytes(),
      owner,
      key,
    );
    expect(retained.events.length, 1);
    expect(local.store.count, 2);
    expect(await File('${file.path}.previous').exists(), false);
  });

  test(
    'background snapshot never truncates a partially appended line',
    () async {
      await account('one');
      final file = File('${local.store.storageDir.path}/segment-000001.jsonl');
      await file.writeAsString('{"partial"', mode: FileMode.append);
      final before = await file.readAsBytes();
      await expectLater(
        local.snapshot(owner, background: true),
        throwsA(isA<StorageFailure>()),
      );
      expect(await file.readAsBytes(), before);
    },
  );

  testWidgets(
    'Arabic guest screen at narrow size keeps local use accessible and validates form',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [cloudLocalProvider.overrideWithValue(local)],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: CloudScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('متابعة الاستخدام المحلي'), findsOneWidget);
      await tester.tap(find.text('تسجيل الدخول'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل بريداً إلكترونياً صالحاً.'), findsOneWidget);
      expect(requests, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
