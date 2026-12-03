import 'package:flutter/foundation.dart';

/// سجل دفعة شهرية واحدة في الجمعية (دور واحد).
@immutable
class CirclePaymentRecord {
  const CirclePaymentRecord({required this.roundIndex, required this.paidAtUtc});

  /// رقم الدور (يبدأ من 1).
  final int roundIndex;

  /// وقت تسجيل الدفعة بالتوقيت العالمي.
  final DateTime paidAtUtc;

  Map<String, dynamic> toJson() => {
    'roundIndex': roundIndex,
    'paidAtUtc': paidAtUtc.toUtc().toIso8601String(),
  };

  factory CirclePaymentRecord.fromJson(Map<String, dynamic> json) {
    return CirclePaymentRecord(
      roundIndex: json['roundIndex'] as int,
      paidAtUtc: DateTime.parse(json['paidAtUtc'] as String).toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CirclePaymentRecord &&
      other.roundIndex == roundIndex &&
      other.paidAtUtc == paidAtUtc;

  @override
  int get hashCode => Object.hash(roundIndex, paidAtUtc);
}

/// حالة دور محدد في الجمعية بالنسبة للمستخدم.
enum CircleRoundStatus {
  /// دُفع قسط هذا الدور.
  paid,

  /// الدور الحالي ولم يُدفع بعد.
  due,

  /// دور سابق لم يُسجّل دفعه.
  overdue,

  /// دور قادم.
  upcoming,
}

/// الجمعية (ROSCA): مجموعة تدفع كل شهر قسطاً ثابتاً ويستلم عضو واحد المبلغ كاملاً بالدور.
///
/// المبالغ بالقروش الجديدة (1 ليرة جديدة = 100 قرش) وبأعداد صحيحة فقط.
@immutable
class SavingsCircle {
  SavingsCircle({
    required this.id,
    required this.name,
    required this.monthlyShareQirsh,
    required this.membersCount,
    required this.myTurnIndex,
    required DateTime startMonth,
    this.contributions = const [],
    this.received = false,
    this.receivedAtUtc,
    this.note,
    this.archived = false,
  }) : startMonth = DateTime(startMonth.year, startMonth.month);

  static const int minMembers = 2;
  static const int maxMembers = 60;

  final String id;
  final String name;

  /// قسط الشهر الواحد بالقروش الجديدة.
  final int monthlyShareQirsh;

  /// عدد الأعضاء = عدد الأدوار = عدد الأشهر.
  final int membersCount;

  /// ترتيب دوري في الاستلام (يبدأ من 1).
  final int myTurnIndex;

  /// أول شهر في الجمعية (أول يوم من الشهر بالتوقيت المحلي).
  final DateTime startMonth;

  /// الدفعات المسجلة.
  final List<CirclePaymentRecord> contributions;

  /// هل استلمت مبلغ الجمعية.
  final bool received;
  final DateTime? receivedAtUtc;
  final String? note;
  final bool archived;

  // ---------------------------------------------------------------------------
  // الحسابات
  // ---------------------------------------------------------------------------

  /// إجمالي ما يُستلم في الدور = القسط × عدد الأعضاء.
  int get totalPotQirsh => monthlyShareQirsh * membersCount;

  /// الشهر المقابل لدور معين (1-based).
  DateTime monthForRound(int roundIndex) =>
      DateTime(startMonth.year, startMonth.month + roundIndex - 1);

  /// شهر دوري في الاستلام.
  DateTime get myTurnMonth => monthForRound(myTurnIndex);

  /// آخر شهر في الجمعية.
  DateTime get lastMonth => monthForRound(membersCount);

  /// رقم الدور الخام في تاريخ معين (قد يكون أقل من 1 قبل البدء أو أكبر من عدد الأعضاء بعد الانتهاء).
  int rawRoundAt(DateTime now) =>
      (now.year - startMonth.year) * 12 + (now.month - startMonth.month) + 1;

  /// رقم الدور الحالي محصوراً بين 1 وعدد الأعضاء.
  int currentRound(DateTime now) => rawRoundAt(now).clamp(1, membersCount);

  bool hasStarted(DateTime now) => rawRoundAt(now) >= 1;

  bool isFinished(DateTime now) => rawRoundAt(now) > membersCount;

  /// عدد الأشهر المتبقية حتى دوري (0 = هذا الشهر، سالب = مضى).
  int monthsUntilMyTurn(DateTime now) => myTurnIndex - rawRoundAt(now);

  bool isRoundPaid(int roundIndex) =>
      contributions.any((c) => c.roundIndex == roundIndex);

  /// عدد الأدوار المدفوعة (دون تكرار).
  int get paidRoundsCount =>
      contributions.map((c) => c.roundIndex).toSet().length;

  /// مجموع ما دفعته حتى الآن.
  int get paidAmountQirsh => paidRoundsCount * monthlyShareQirsh;

  /// المتبقي عليّ دفعه حتى نهاية الجمعية.
  int get remainingToPayQirsh =>
      (membersCount - paidRoundsCount).clamp(0, membersCount) *
      monthlyShareQirsh;

  /// صافي موقفي: موجب = لي عند الجمعية (ادخار)، سالب = عليّ للجمعية بعد الاستلام.
  int get netPositionQirsh =>
      paidAmountQirsh - (received ? totalPotQirsh : 0);

  CircleRoundStatus statusOf(int roundIndex, DateTime now) {
    if (isRoundPaid(roundIndex)) return CircleRoundStatus.paid;
    final raw = rawRoundAt(now);
    if (roundIndex == raw) return CircleRoundStatus.due;
    if (roundIndex < raw) return CircleRoundStatus.overdue;
    return CircleRoundStatus.upcoming;
  }

  /// الأدوار السابقة أو الحالية غير المدفوعة.
  int unpaidDueRoundsCount(DateTime now) {
    final upTo = rawRoundAt(now).clamp(0, membersCount);
    var count = 0;
    for (var r = 1; r <= upTo; r++) {
      if (!isRoundPaid(r)) count++;
    }
    return count;
  }

  /// الأدوار السابقة (قبل الدور الحالي) غير المدفوعة.
  int overdueRoundsCount(DateTime now) {
    final upTo = (rawRoundAt(now) - 1).clamp(0, membersCount);
    var count = 0;
    for (var r = 1; r <= upTo; r++) {
      if (!isRoundPaid(r)) count++;
    }
    return count;
  }

  /// هل اكتملت الجمعية بالكامل (كل الأقساط مدفوعة والمبلغ مستلم).
  bool get isCompleted => received && paidRoundsCount >= membersCount;

  /// التحقق من صحة الحقول؛ يعيد رسالة خطأ عربية أو null.
  static String? validate({
    required String name,
    required int monthlyShareQirsh,
    required int membersCount,
    required int myTurnIndex,
  }) {
    if (name.trim().isEmpty) return 'اكتب اسماً للجمعية.';
    if (monthlyShareQirsh <= 0) return 'القسط الشهري لازم يكون أكبر من الصفر.';
    if (membersCount < minMembers || membersCount > maxMembers) {
      return 'عدد الأعضاء بين $minMembers و$maxMembers.';
    }
    if (myTurnIndex < 1 || myTurnIndex > membersCount) {
      return 'دورك لازم يكون بين 1 و$membersCount.';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // تعديلات غير قابلة للتغيير
  // ---------------------------------------------------------------------------

  SavingsCircle withRoundPaid(int roundIndex, DateTime paidAtUtc) {
    if (isRoundPaid(roundIndex)) return this;
    final next = [
      ...contributions,
      CirclePaymentRecord(roundIndex: roundIndex, paidAtUtc: paidAtUtc.toUtc()),
    ]..sort((a, b) => a.roundIndex.compareTo(b.roundIndex));
    return copyWith(contributions: List.unmodifiable(next));
  }

  SavingsCircle withRoundUnpaid(int roundIndex) => copyWith(
    contributions: List.unmodifiable(
      contributions.where((c) => c.roundIndex != roundIndex),
    ),
  );

  SavingsCircle markReceived(DateTime atUtc) =>
      copyWith(received: true, receivedAtUtc: atUtc.toUtc());

  SavingsCircle unmarkReceived() =>
      copyWith(received: false, clearReceivedAt: true);

  SavingsCircle copyWith({
    String? name,
    int? monthlyShareQirsh,
    int? membersCount,
    int? myTurnIndex,
    DateTime? startMonth,
    List<CirclePaymentRecord>? contributions,
    bool? received,
    DateTime? receivedAtUtc,
    bool clearReceivedAt = false,
    String? note,
    bool clearNote = false,
    bool? archived,
  }) {
    final members = membersCount ?? this.membersCount;
    return SavingsCircle(
      id: id,
      name: name ?? this.name,
      monthlyShareQirsh: monthlyShareQirsh ?? this.monthlyShareQirsh,
      membersCount: members,
      myTurnIndex: myTurnIndex ?? this.myTurnIndex,
      startMonth: startMonth ?? this.startMonth,
      // الأدوار الزائدة بعد تقليص عدد الأعضاء تُحذف.
      contributions: (contributions ?? this.contributions)
          .where((c) => c.roundIndex >= 1 && c.roundIndex <= members)
          .toList(growable: false),
      received: received ?? this.received,
      receivedAtUtc: clearReceivedAt
          ? null
          : (receivedAtUtc ?? this.receivedAtUtc),
      note: clearNote ? null : (note ?? this.note),
      archived: archived ?? this.archived,
    );
  }

  // ---------------------------------------------------------------------------
  // JSON
  // ---------------------------------------------------------------------------

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'monthlyShareQirsh': monthlyShareQirsh,
    'membersCount': membersCount,
    'myTurnIndex': myTurnIndex,
    'startMonth':
        '${startMonth.year.toString().padLeft(4, '0')}-${startMonth.month.toString().padLeft(2, '0')}',
    'contributions': contributions.map((c) => c.toJson()).toList(),
    'received': received,
    'receivedAtUtc': receivedAtUtc?.toUtc().toIso8601String(),
    'note': note,
    'archived': archived,
  };

  factory SavingsCircle.fromJson(Map<String, dynamic> json) {
    final start = (json['startMonth'] as String).split('-');
    return SavingsCircle(
      id: json['id'] as String,
      name: json['name'] as String,
      monthlyShareQirsh: json['monthlyShareQirsh'] as int,
      membersCount: json['membersCount'] as int,
      myTurnIndex: json['myTurnIndex'] as int,
      startMonth: DateTime(int.parse(start[0]), int.parse(start[1])),
      contributions: List.unmodifiable(
        ((json['contributions'] as List<dynamic>?) ?? const [])
            .map((e) => CirclePaymentRecord.fromJson(e as Map<String, dynamic>)),
      ),
      received: (json['received'] as bool?) ?? false,
      receivedAtUtc: json['receivedAtUtc'] == null
          ? null
          : DateTime.parse(json['receivedAtUtc'] as String).toUtc(),
      note: json['note'] as String?,
      archived: (json['archived'] as bool?) ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SavingsCircle &&
      other.id == id &&
      other.name == name &&
      other.monthlyShareQirsh == monthlyShareQirsh &&
      other.membersCount == membersCount &&
      other.myTurnIndex == myTurnIndex &&
      other.startMonth == startMonth &&
      listEquals(other.contributions, contributions) &&
      other.received == received &&
      other.receivedAtUtc == receivedAtUtc &&
      other.note == note &&
      other.archived == archived;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    monthlyShareQirsh,
    membersCount,
    myTurnIndex,
    startMonth,
    Object.hashAll(contributions),
    received,
    receivedAtUtc,
    note,
    archived,
  );
}
