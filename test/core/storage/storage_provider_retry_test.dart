import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/storage/storage_failure.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class _CorruptThenReadableSettings implements AppSettingsRepository {
  int reads = 0;

  @override
  Future<AppSettings> loadSettings() async {
    reads++;
    if (reads == 1) throw CorruptDataFailure('synthetic-settings.json');
    return AppSettings.defaultSettings;
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    fail('A failed read must not write settings.');
  }
}

void main() {
  test(
    'settings expose corruption without retrying until explicit refresh',
    () async {
      final repository = _CorruptThenReadableSettings();
      final container = ProviderContainer.test(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(repository),
        ],
      );
      final subscription = container.listen(
        settingsControllerProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);

      await expectLater(
        container.read(settingsControllerProvider.future),
        throwsA(isA<CorruptDataFailure>()),
      );
      expect(container.read(settingsControllerProvider).hasError, isTrue);
      expect(repository.reads, 1);

      final refreshed = await container.refresh(
        settingsControllerProvider.future,
      );
      expect(refreshed, AppSettings.defaultSettings);
      expect(repository.reads, 2);
    },
  );
}
