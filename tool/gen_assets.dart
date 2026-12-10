// Generates ALTRA branding assets from the official logo.
// Run from the project root: dart run tool/gen_assets.dart
//
// Produces:
//  - assets/branding/altra_logo.png        (official logo, unchanged pixels)
//  - assets/branding/altra_mark.png        (wallet mark cropped from the logo)
//  - android mipmap launcher icons (legacy + adaptive foreground)
import 'dart:io';

import 'package:image/image.dart' as img;

const bg = (r: 0x11, g: 0x11, b: 0x11);

void main() {
  final src = img.decodeWebP(
    File('assets/branding/altra_logo_source.webp').readAsBytesSync(),
  );
  if (src == null) {
    stderr.writeln('Could not decode logo');
    exit(1);
  }
  stdout.writeln('Logo: ${src.width}x${src.height}');

  // 1. Full logo as PNG (identical pixels).
  File('assets/branding/altra_logo.png').writeAsBytesSync(img.encodePng(src));

  // 2. Wallet mark: square crop around the wallet (scaled for 1024 source).
  final s = src.width / 1024.0;
  final cx = (517 * s).round();
  final cy = (410 * s).round();
  final half = (268 * s).round();
  final mark = img.copyCrop(
    src,
    x: cx - half,
    y: cy - half,
    width: half * 2,
    height: half * 2,
  );
  File('assets/branding/altra_mark.png').writeAsBytesSync(img.encodePng(mark));

  // 3. Legacy launcher icons: wallet mark on brand background.
  const legacy = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final e in legacy.entries) {
    final size = e.value;
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas, color: img.ColorRgba8(bg.r, bg.g, bg.b, 255));
    final inner = (size * 0.86).round();
    final scaled = img.copyResize(mark, width: inner, height: inner,
        interpolation: img.Interpolation.average);
    img.compositeImage(canvas, scaled,
        dstX: (size - inner) ~/ 2, dstY: (size - inner) ~/ 2);
    _write('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png', canvas);
  }

  // 4. Adaptive icon foreground (108dp canvas, content inside 72dp safe zone).
  const adaptive = {
    'mdpi': 108,
    'hdpi': 162,
    'xhdpi': 216,
    'xxhdpi': 324,
    'xxxhdpi': 432,
  };
  for (final e in adaptive.entries) {
    final size = e.value;
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas, color: img.ColorRgba8(bg.r, bg.g, bg.b, 255));
    final inner = (size * 0.62).round();
    final scaled = img.copyResize(mark, width: inner, height: inner,
        interpolation: img.Interpolation.average);
    img.compositeImage(canvas, scaled,
        dstX: (size - inner) ~/ 2, dstY: (size - inner) ~/ 2);
    _write('android/app/src/main/res/mipmap-${e.key}/ic_launcher_foreground.png',
        canvas);
  }
  stdout.writeln('Done.');
}

void _write(String path, img.Image image) {
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.writeAsBytesSync(img.encodePng(image));
  stdout.writeln('wrote $path');
}
