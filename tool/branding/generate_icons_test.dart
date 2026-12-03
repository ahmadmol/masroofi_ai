// يولّد أيقونات Android والشعار من MasroofiLogoPainter.
// التشغيل: flutter test tool/branding/generate_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:masroofi_ai/core/design_system/components/masroofi_logo.dart';

Future<void> _render(LogoVariant v, int px, String path) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  MasroofiLogoPainter(variant: v).paint(canvas, Size(px.toDouble(), px.toDouble()));
  final image = await recorder.endRecording().toImage(px, px);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File(path)..createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('generate launcher icons', () async {
    const res = 'android/app/src/main/res';
    const legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    const adaptive = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432};
    for (final e in legacy.entries) {
      await _render(LogoVariant.full, e.value, '$res/mipmap-${e.key}/ic_launcher.png');
      await _render(LogoVariant.round, e.value, '$res/mipmap-${e.key}/ic_launcher_round.png');
    }
    for (final e in adaptive.entries) {
      await _render(LogoVariant.foreground, e.value, '$res/mipmap-${e.key}/ic_launcher_foreground.png');
      await _render(LogoVariant.monochrome, e.value, '$res/mipmap-${e.key}/ic_launcher_monochrome.png');
    }
    await _render(LogoVariant.full, 1024, 'assets/branding/masroofi_logo_1024.png');
    await _render(LogoVariant.full, 512, 'assets/branding/masroofi_icon_512.png');
    await _render(LogoVariant.foreground, 432, '$res/drawable/splash_logo.png');
  });
}
