import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ledger/ledger_event_types.dart';
import '../../core/storage/app_directories.dart';
import '../../core/storage/local_event_store.dart';
import '../../core/storage/local_event_store_provider.dart';
import '../savings_circles/data/savings_circles_repository.dart';
import '../settings/presentation/settings_controller.dart';
import 'cloud_archive.dart';
import 'cloud_session.dart';
import 'supabase_api.dart';

final cloudLocalProvider = Provider(
  (ref) => CloudLocalData(
    ref.watch(appDirectoriesProvider),
    ref.watch(localEventStoreProvider),
    ref.watch(savingsCirclesRepositoryProvider),
  ),
);

class CloudBackup {
  CloudBackup(this.session, this.local);
  final CloudSession session;
  final CloudLocalData local;

  Future<CloudStatus> status() async {
    final state = session.status();
    if (!state.enrolled) return state;
    return session.status(
      rollback: await (await local.rollbackFile(session.uid)).exists(),
    );
  }

  Future<List<RemoteCopy>> copies() async =>
      session.api.list(await session.token(), session.uid);

  Future<void> enroll(
    String key, {
    required bool first,
    String? verifyName,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(key)) throw invalidArchive;
    final remote = await copies();
    if (first && remote.isNotEmpty) {
      throw const CloudFailure(
        'لديك نسخة محفوظة بالفعل. استخدم مفتاحها السابق.',
      );
    }
    if (remote.isNotEmpty) {
      final name = verifyName ?? remote.first.name;
      if (!remote.any((item) => item.name == name)) {
        throw const CloudFailure('تغيّرت النسخ. اختر النسخة من جديد.');
      }
      final data = await session.api.get(
        await session.token(),
        session.uid,
        name,
      );
      await CloudArchive.open(data, session.uid, key);
    } else if (!first) {
      throw const CloudFailure('لم نجد نسخة لهذا الحساب.');
    }
    await session.enroll(key);
  }

  Future<bool> backup({bool background = false, String? confirmedHead}) async {
    if (background && !session.automatic) return false;
    final uid = session.uid;
    final key = session.key;
    final archive = await local.snapshot(uid, background: background);
    if (archive.isEmpty) {
      if (background) return false;
      throw const CloudFailure('السجل فارغ. لم نرفع أي بيانات.');
    }
    final digest = await archive.fingerprint();
    if (background && session.digest == digest) return false;
    final remote = await copies();
    final head = remote.firstOrNull?.name;
    if (head != session.lastName &&
        (background || confirmedHead != head || head == null)) {
      throw const CloudFailure(
        'تغيّرت النسخ على جهاز آخر. راجع أحدث نسخة قبل النسخ اليدوي.',
      );
    }
    final token = await session.token();
    if (head != null && head != session.lastName) {
      await CloudArchive.open(
        await session.api.get(token, uid, head),
        uid,
        key,
      );
    }
    final name = await session.api.upload(token, uid, await archive.seal(key));
    await session.verified(name, digest);
    try {
      await session.api.prune(token, uid, name);
    } catch (_) {
      await session.warn(
        'تم حفظ النسخة. تعذّر تنظيف النسخ الأقدم من آخر سبع نسخ.',
      );
    }
    return true;
  }

  Future<CloudArchive> preview(RemoteCopy? copy) async {
    final owner = session.uid;
    final data = copy == null
        ? await (await local.rollbackFile(owner)).readAsBytes()
        : await session.api.get(await session.token(), owner, copy.name);
    final archive = await CloudArchive.open(data, owner, session.key);
    if (copy != null && archive.isEmpty) throw invalidArchive;
    return archive;
  }

  Future<void> restore(CloudArchive archive) async {
    if (archive.owner != session.uid) throw invalidArchive;
    final current = await local.snapshot(session.uid);
    await session.restoring();
    await local.replaceSafely(current, archive, session.key);
    await session.warn(null);
  }
}

Future<bool> runDailyBackup() async {
  try {
    return await CloudSession.run((session) async {
      if (!session.automatic) return true;
      final dirs = AppDirectories();
      final store = LocalEventStore(
        await dirs.getEventLogDir(),
        supportedEventTypes: LedgerEventTypes.supportedV1,
      );
      try {
        final local = CloudLocalData(
          dirs,
          store,
          LocalSavingsCirclesRepository(appDirectories: dirs),
        );
        await CloudBackup(session, local).backup(background: true);
        return true;
      } on CloudFailure catch (e) {
        await session.warn(e.message);
        return !e.retry;
      } catch (_) {
        await session.warn(
          'تعذّر النسخ التلقائي. تحقّق من بيانات الجهاز والاتصال.',
        );
        return false;
      } finally {
        await store.dispose();
      }
    });
  } catch (_) {
    return false;
  }
}
