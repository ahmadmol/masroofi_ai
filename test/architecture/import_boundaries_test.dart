import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _knownFeatureDependencies = <String, Set<String>>{
  'core/ledger/ledger_projection.dart': {
    'features/accounts/domain/financial_account.dart',
    'features/budgets/domain/category_budget.dart',
    'features/categories/domain/category.dart',
    'features/debts/domain/financial_debt.dart',
    'features/obligations/domain/recurring_obligation.dart',
    'features/quick_entry/domain/transaction_template.dart',
    'features/transactions/domain/financial_transaction.dart',
  },
  'core/ledger/ledger_read_model_provider.dart': {
    'features/accounts/data/event_sourced_accounts_repository.dart',
    'features/settings/presentation/settings_controller.dart',
  },
  'core/storage/local_event_store_provider.dart': {
    'features/settings/presentation/settings_controller.dart',
  },
  'core/notifications/local_notification_service.dart': {
    'features/debts/domain/financial_debt.dart',
    'features/settings/domain/app_settings.dart',
    'features/settings/presentation/settings_controller.dart',
    'features/transactions/domain/financial_transaction.dart',
  },
  // إشعار نظام لكل حركة: يقرأ الإعدادات ونوع الحركة مثل خدمة الإشعارات المحلية.
  'core/notifications/transaction_alerts_service.dart': {
    'features/settings/domain/app_settings.dart',
    'features/settings/presentation/settings_controller.dart',
    'features/transactions/domain/financial_transaction.dart',
  },
  'core/security/app_lock_controller.dart': {
    'features/settings/presentation/settings_controller.dart',
  },
  'core/security/app_lock_gate.dart': {
    'features/settings/presentation/app_lock_screen.dart',
    'features/settings/presentation/settings_controller.dart',
  },
  'core/design_system/components/settings_tiles.dart': {
    'features/settings/domain/app_settings.dart',
  },
};

void main() {
  test('core adds no new direct feature dependencies', () {
    final directive = RegExp(
      r'^\s*(?:import|export)\s+[^;]+;',
      multiLine: true,
    );
    final uriLiteral = RegExp(r"""['"]([^'"]+)['"]""");
    const package = 'package:masroofi_ai/';
    final newDependencies = <String>[];
    final files = Directory(p.join('lib', 'core')).listSync(recursive: true);
    for (final file in files.whereType<File>()) {
      if (p.extension(file.path) != '.dart') continue;
      final source = p.split(p.relative(file.path, from: 'lib')).join('/');
      final contents = file.readAsStringSync();
      for (final statement in directive.allMatches(contents)) {
        for (final match in uriLiteral.allMatches(statement[0]!)) {
          final uri = match[1]!;
          final String dependency;
          if (uri.startsWith(package)) {
            dependency = uri.substring(package.length);
          } else if (Uri.parse(uri).hasScheme) {
            continue;
          } else {
            dependency = p.posix.normalize(
              p.posix.join(p.posix.dirname(source), uri),
            );
          }
          if (dependency.startsWith('features/') &&
              !(_knownFeatureDependencies[source]?.contains(dependency) ??
                  false)) {
            newDependencies.add('$source → $dependency');
          }
        }
      }
    }
    expect(newDependencies..sort(), isEmpty);
  });
}
