import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/platform/installed_app_info.dart';
import '../../../core/storage/data_integrity_report.dart';

Future<void> showDataIntegrityReport(
  BuildContext context,
  DataIntegrityReport report,
) {
  final result = InstalledAppInfo.read().then(
    (version) => report.read(version: version),
  );
  return showDialog<void>(
    context: context,
    builder: (context) => FutureBuilder(
      future: result,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final text = data == null
            ? null
            : const JsonEncoder.withIndent('  ').convert(data);
        return AlertDialog(
          title: const Text('تقرير سلامة البيانات'),
          scrollable: true,
          content: switch (text) {
            final String value => SelectableText(
              value,
              textDirection: TextDirection.ltr,
            ),
            null when snapshot.hasError => const Text(
              'تعذّرت قراءة التقرير. حاول مرة أخرى.',
            ),
            null => const Center(child: CircularProgressIndicator()),
          },
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
            if (text != null)
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('نسخ التقرير'),
              ),
          ],
        );
      },
    ),
  );
}
