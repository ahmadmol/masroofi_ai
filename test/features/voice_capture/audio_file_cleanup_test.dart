import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:masroofi_ai/core/audio/audio_capture_failure.dart';
import 'package:masroofi_ai/features/voice_capture/data/local_audio_recorder_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;
  late LocalAudioRecorderService recorder;
  late File ledger;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.llfbandit.record/messages'),
          (_) async => null,
        );
    support = await Directory.systemTemp.createTemp('script03_cleanup_');
    recorder = LocalAudioRecorderService(supportDirectory: () async => support);
    ledger = File('${support.path}/masroofi/v1/event-log/segment.jsonl');
    await ledger.parent.create(recursive: true);
    await ledger.writeAsString('ledger must remain byte-identical');
  });
  tearDown(() async => support.delete(recursive: true));

  test(
    'deletes only session WAV and empty directory; preserves ledger and peers',
    () async {
      final audio = File('${support.path}/voice_temp/cap_1/recording.wav');
      await audio.parent.create(recursive: true);
      await audio.writeAsBytes([1, 2, 3]);
      final peer = File('${support.path}/voice_temp/cap_2/recording.wav');
      await peer.parent.create();
      await peer.writeAsBytes([4]);
      await recorder.deleteAudioFile(audio.path);
      expect(await audio.exists(), isFalse);
      expect(await audio.parent.exists(), isFalse);
      expect(await peer.readAsBytes(), [4]);
      expect(await ledger.readAsString(), 'ledger must remain byte-identical');
      await recorder.deleteAudioFile(audio.path); // Idempotent cancellation.
    },
  );

  test(
    'rejects ledger, traversal, and lookalike directories before deletion',
    () async {
      final lookalike = File(
        '${support.path}/voice_temp_backup/cap_1/recording.wav',
      );
      await lookalike.parent.create(recursive: true);
      await lookalike.writeAsString('keep');
      for (final path in [
        ledger.path,
        lookalike.path,
        '${support.path}/voice_temp/cap_1/../../masroofi/v1/event-log/segment.jsonl',
      ]) {
        await expectLater(
          recorder.deleteAudioFile(path),
          throwsA(isA<AudioStorageFailure>()),
        );
      }
      expect(await ledger.readAsString(), 'ledger must remain byte-identical');
      expect(await lookalike.readAsString(), 'keep');
    },
  );

  test('does not recursively remove other session contents', () async {
    final audio = File('${support.path}/voice_temp/cap_1/recording.wav');
    await audio.parent.create(recursive: true);
    await audio.writeAsBytes([1]);
    final other = File('${audio.parent.path}/keep.txt');
    await other.writeAsString('keep');
    await recorder.deleteAudioFile(audio.path);
    expect(await other.readAsString(), 'keep');
    expect(await ledger.readAsString(), 'ledger must remain byte-identical');
  });
}
