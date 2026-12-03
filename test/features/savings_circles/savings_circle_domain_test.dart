import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/storage/app_directories.dart';
import 'package:masroofi_ai/core/storage/atomic_json_file.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/features/savings_circles/data/savings_circles_repository.dart';
import 'package:masroofi_ai/features/savings_circles/domain/savings_circle.dart';

SavingsCircle _circle({
  int share = 500000, // 5,000 ل.س جديدة
  int members = 10,
  int myTurn = 7,
  DateTime? start,
  List<CirclePaymentRecord> contributions = const [],
  bool received = false,
}) => SavingsCircle(
  id: 'c1',
  name: 'جمعية الشغل',
  monthlyShareQirsh: share,
  membersCount: members,
  myTurnIndex: myTurn,
  startMonth: start ?? DateTime(2026, 11),
  contributions: contributions,
  received: received,
);

void main() {
  group('SavingsCircle math', () {
    test('pot is share × members in integer qirsh', () {
      final c = _circle(share: 123456, members: 12);
      expect(c.totalPotQirsh, 123456 * 12);
    });

    test('start month is normalised to the first of the month', () {
      final c = _circle(start: DateTime(2026, 11, 23, 14, 5));
      expect(c.startMonth, DateTime(2026, 11));
    });

    test('current round follows calendar months and clamps', () {
      final c = _circle(start: DateTime(2026, 11), members: 10);
      expect(c.rawRoundAt(DateTime(2026, 10, 31)), 0);
      expect(c.hasStarted(DateTime(2026, 10, 31)), isFalse);
      expect(c.currentRound(DateTime(2026, 10, 31)), 1);
      expect(c.rawRoundAt(DateTime(2026, 11, 1)), 1);
      expect(c.rawRoundAt(DateTime(2027, 1, 15)), 3);
      expect(c.currentRound(DateTime(2027, 1, 15)), 3);
      expect(c.rawRoundAt(DateTime(2027, 8, 31)), 10);
      expect(c.isFinished(DateTime(2027, 8, 31)), isFalse);
      expect(c.isFinished(DateTime(2027, 9, 1)), isTrue);
      expect(c.currentRound(DateTime(2028, 3, 1)), 10);
    });

    test('my turn month crosses the year boundary', () {
      final c = _circle(start: DateTime(2026, 11), myTurn: 7);
      expect(c.myTurnMonth, DateTime(2027, 5));
      expect(c.monthForRound(1), DateTime(2026, 11));
      expect(c.monthForRound(3), DateTime(2027, 1));
      expect(c.lastMonth, DateTime(2027, 8));
    });

    test('months until my turn counts down to zero then negative', () {
      final c = _circle(start: DateTime(2026, 11), myTurn: 7);
      expect(c.monthsUntilMyTurn(DateTime(2026, 12, 2)), 5);
      expect(c.monthsUntilMyTurn(DateTime(2027, 5, 20)), 0);
      expect(c.monthsUntilMyTurn(DateTime(2027, 6, 1)), -1);
    });

    test('payments: totals, remaining, duplicates ignored', () {
      var c = _circle(share: 1000, members: 5);
      final at = DateTime.utc(2026, 11, 3);
      c = c.withRoundPaid(1, at).withRoundPaid(2, at).withRoundPaid(2, at);
      expect(c.paidRoundsCount, 2);
      expect(c.contributions.length, 2);
      expect(c.paidAmountQirsh, 2000);
      expect(c.remainingToPayQirsh, 3000);
      expect(c.isRoundPaid(2), isTrue);
      c = c.withRoundUnpaid(2);
      expect(c.isRoundPaid(2), isFalse);
      expect(c.paidAmountQirsh, 1000);
    });

    test('round statuses and overdue counting', () {
      final c = _circle(
        start: DateTime(2026, 11),
      ).withRoundPaid(1, DateTime.utc(2026, 11, 5));
      final now = DateTime(2027, 1, 10); // الدور 3
      expect(c.statusOf(1, now), CircleRoundStatus.paid);
      expect(c.statusOf(2, now), CircleRoundStatus.overdue);
      expect(c.statusOf(3, now), CircleRoundStatus.due);
      expect(c.statusOf(4, now), CircleRoundStatus.upcoming);
      expect(c.overdueRoundsCount(now), 1);
      expect(c.unpaidDueRoundsCount(now), 2);
    });

    test('net position flips after receiving the pot', () {
      var c = _circle(share: 1000, members: 4, myTurn: 2);
      final at = DateTime.utc(2026, 11, 1);
      c = c.withRoundPaid(1, at).withRoundPaid(2, at);
      expect(c.netPositionQirsh, 2000);
      c = c.markReceived(at);
      expect(c.netPositionQirsh, 2000 - 4000);
      c = c.withRoundPaid(3, at).withRoundPaid(4, at);
      expect(c.netPositionQirsh, 0);
      expect(c.isCompleted, isTrue);
      expect(c.unmarkReceived().receivedAtUtc, isNull);
    });

    test('shrinking members drops contributions beyond the new size', () {
      final at = DateTime.utc(2026, 11, 1);
      final c = _circle(members: 6, myTurn: 2)
          .withRoundPaid(5, at)
          .withRoundPaid(6, at)
          .withRoundPaid(1, at)
          .copyWith(membersCount: 4);
      expect(c.contributions.map((e) => e.roundIndex), [1]);
    });

    test('validation messages', () {
      expect(
        SavingsCircle.validate(
          name: ' ',
          monthlyShareQirsh: 1,
          membersCount: 5,
          myTurnIndex: 1,
        ),
        isNotNull,
      );
      expect(
        SavingsCircle.validate(
          name: 'x',
          monthlyShareQirsh: 0,
          membersCount: 5,
          myTurnIndex: 1,
        ),
        isNotNull,
      );
      expect(
        SavingsCircle.validate(
          name: 'x',
          monthlyShareQirsh: 100,
          membersCount: 1,
          myTurnIndex: 1,
        ),
        isNotNull,
      );
      expect(
        SavingsCircle.validate(
          name: 'x',
          monthlyShareQirsh: 100,
          membersCount: 5,
          myTurnIndex: 6,
        ),
        isNotNull,
      );
      expect(
        SavingsCircle.validate(
          name: 'x',
          monthlyShareQirsh: 100,
          membersCount: 5,
          myTurnIndex: 5,
        ),
        isNull,
      );
    });
  });

  group('JSON', () {
    test('round-trips every field', () {
      final original = _circle(
        start: DateTime(2026, 11),
        contributions: [
          CirclePaymentRecord(
            roundIndex: 1,
            paidAtUtc: DateTime.utc(2026, 11, 2, 9, 30),
          ),
          CirclePaymentRecord(
            roundIndex: 2,
            paidAtUtc: DateTime.utc(2026, 12, 1, 18),
          ),
        ],
      ).markReceived(DateTime.utc(2027, 5, 3)).copyWith(
        note: 'أبو سامر المسؤول',
        archived: true,
      );
      final decoded = SavingsCircle.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );
      expect(decoded, original);
      expect(decoded.startMonth, DateTime(2026, 11));
      expect(decoded.receivedAtUtc, DateTime.utc(2027, 5, 3));
      expect(decoded.contributions.first.paidAtUtc.isUtc, isTrue);
    });

    test('missing optional fields fall back to defaults', () {
      final c = SavingsCircle.fromJson({
        'id': 'a',
        'name': 'ب',
        'monthlyShareQirsh': 100,
        'membersCount': 3,
        'myTurnIndex': 2,
        'startMonth': '2027-02',
      });
      expect(c.contributions, isEmpty);
      expect(c.received, isFalse);
      expect(c.archived, isFalse);
      expect(c.note, isNull);
    });
  });

  group('LocalSavingsCirclesRepository', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('circles_test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('empty when no file, then persists and reloads', () async {
      final repo = LocalSavingsCirclesRepository(
        appDirectories: AppDirectories(overrideBaseDir: dir),
      );
      expect(await repo.loadAll(), isEmpty);

      final circle = _circle().withRoundPaid(1, DateTime.utc(2026, 11, 1));
      await repo.saveAll([circle]);

      final fresh = LocalSavingsCirclesRepository(
        appDirectories: AppDirectories(overrideBaseDir: dir),
      );
      expect(await fresh.loadAll(), [circle]);

      final files = await dir
          .list(recursive: true)
          .map((e) => e.path.split(Platform.pathSeparator).last)
          .toList();
      expect(files, contains(LocalSavingsCirclesRepository.fileName));
    });

    test('refuses a newer schema version', () async {
      final file = AtomicJsonFile(File('${dir.path}/circles.json'));
      await file.write({'schemaVersion': 99, 'circles': <Object>[]});
      final repo = LocalSavingsCirclesRepository(
        appDirectories: AppDirectories(overrideBaseDir: dir),
        atomicJsonFileOverride: file,
      );
      expect(repo.loadAll(), throwsA(isA<UnsupportedSchemaVersionFailure>()));
    });
  });
}
