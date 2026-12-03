import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/savings_circles_repository.dart';
import '../domain/savings_circle.dart';

/// مزود قائمة الجمعيات (المؤرشفة وغير المؤرشفة).
final savingsCirclesProvider =
    AsyncNotifierProvider<SavingsCirclesController, List<SavingsCircle>>(
      SavingsCirclesController.new,
      retry: (_, _) => null,
    );

class SavingsCirclesController extends AsyncNotifier<List<SavingsCircle>> {
  Future<void>? _lastWrite;

  @override
  Future<List<SavingsCircle>> build() =>
      ref.watch(savingsCirclesRepositoryProvider).loadAll();

  /// تطبيق تعديل على القائمة وحفظها بالتسلسل (لا تتداخل عمليات الكتابة).
  Future<void> _mutate(
    List<SavingsCircle> Function(List<SavingsCircle> current) change,
  ) {
    final previous = _lastWrite;
    final completer = Completer<void>();
    _lastWrite = completer.future;
    return () async {
      try {
        if (previous != null) {
          try {
            await previous;
          } catch (_) {}
        }
        final current = state.value ?? await future;
        final next = List<SavingsCircle>.unmodifiable(change(current));
        await ref.read(savingsCirclesRepositoryProvider).saveAll(next);
        if (ref.mounted) state = AsyncData(next);
      } finally {
        completer.complete();
      }
    }();
  }

  Future<void> upsert(SavingsCircle circle) => _mutate((current) {
    final index = current.indexWhere((c) => c.id == circle.id);
    if (index < 0) return [...current, circle];
    return [...current]..[index] = circle;
  });

  Future<void> _update(String id, SavingsCircle Function(SavingsCircle) f) =>
      _mutate(
        (current) => [
          for (final c in current)
            if (c.id == id) f(c) else c,
        ],
      );

  Future<void> setRoundPaid(String id, int roundIndex, {required bool paid}) =>
      _update(
        id,
        (c) => paid
            ? c.withRoundPaid(roundIndex, DateTime.now().toUtc())
            : c.withRoundUnpaid(roundIndex),
      );

  Future<void> setReceived(String id, {required bool received}) => _update(
    id,
    (c) => received ? c.markReceived(DateTime.now().toUtc()) : c.unmarkReceived(),
  );

  Future<void> setArchived(String id, {required bool archived}) =>
      _update(id, (c) => c.copyWith(archived: archived));

  Future<void> remove(String id) =>
      _mutate((current) => current.where((c) => c.id != id).toList());
}
