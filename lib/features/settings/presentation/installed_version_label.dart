import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/platform/installed_app_info.dart';

final _installedVersionProvider = FutureProvider.autoDispose<String?>((
  ref,
) async {
  final info = await InstalledAppInfo.read();
  return info == null ? null : '${info.versionName}+${info.versionCode}';
});

class InstalledVersionLabel extends ConsumerWidget {
  const InstalledVersionLabel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(_installedVersionProvider);
    final theme = Theme.of(context);
    return Text(
      version.when(
        loading: () => 'جارٍ قراءة الإصدار…',
        error: (_, _) => 'رقم الإصدار غير متاح',
        data: (value) =>
            value == null ? 'رقم الإصدار غير متاح' : 'الإصدار $value',
      ),
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.textTheme.bodySmall?.color,
      ),
    );
  }
}
