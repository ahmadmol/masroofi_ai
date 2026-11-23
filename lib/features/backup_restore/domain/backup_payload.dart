import 'backup_manifest.dart';

/// حمولة النسخة الاحتياطية المجمعة قبل التشفير أو بعد فك التشفير
class BackupPayload {
  const BackupPayload({
    required this.manifest,
    required this.settings,
    required this.events,
    this.metadata = const {},
  });

  final BackupManifest manifest;
  final Map<String, dynamic> settings;
  final List<Map<String, dynamic>> events;
  final Map<String, dynamic> metadata;

  Map<String, dynamic> toJson() => {
        'manifest': manifest.toJson(),
        'settings': settings,
        'events': events,
        'metadata': metadata,
      };

  factory BackupPayload.fromJson(Map<String, dynamic> json) {
    return BackupPayload(
      manifest: BackupManifest.fromJson(json['manifest'] as Map<String, dynamic>),
      settings: (json['settings'] as Map<String, dynamic>?) ?? {},
      events: ((json['events'] as List<dynamic>?) ?? [])
          .map((e) => e as Map<String, dynamic>)
          .toList(),
      metadata: (json['metadata'] as Map<String, dynamic>?) ?? {},
    );
  }
}
