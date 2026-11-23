import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/app/masroofi_app.dart';
import 'package:masroofi_ai/features/settings/data/app_settings_repository.dart';
import 'package:masroofi_ai/features/settings/domain/app_settings.dart';
import 'package:masroofi_ai/features/settings/presentation/settings_controller.dart';

class InMemoryAppSettingsRepository implements AppSettingsRepository {
  InMemoryAppSettingsRepository([this.settings = AppSettings.defaultSettings]);
  AppSettings settings;

  @override
  Future<AppSettings> loadSettings() async => settings;

  @override
  Future<void> saveSettings(AppSettings updated) async {
    settings = updated;
  }
}

void main() {
  testWidgets('فحص انطلاق التطبيق بنجاح وظهور شاشة البداية', (WidgetTester tester) async {
    final repository = InMemoryAppSettingsRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MasroofiApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('خلّي مصروفك واضح'), findsOneWidget);
  });
}
