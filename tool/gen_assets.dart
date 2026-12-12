// Generates ALTRA branding assets from the official logo.
// Run from the project root: dart run tool/gen_assets.dart
//
// Produces:
//  - assets/branding/altra_logo.png        (official logo, unchanged pixels)
//  - assets/branding/altra_mark.png        (wallet mark cropped from the logo)
//  - android mipmap launcher icons (legacy + adaptive foreground)
import 'dart:io';

import 'package:image/image.dart' as img;

// Launcher icon tile colour (white).
const iconBg = (r: 0xFF, g: 0xFF, b: 0xFF);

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

  // For the launcher icon only: the mark with the logo's black backdrop
  // made transparent, so it can sit on the white tile. The wallet pixels are
  // not changed.
  final iconMark = _cutOutBackdrop(mark);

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
    img.fill(canvas, color: img.ColorRgba8(iconBg.r, iconBg.g, iconBg.b, 255));
    final inner = (size * 0.86).round();
    final scaled = img.copyResize(iconMark, width: inner, height: inner,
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
    // Transparent: the white tile comes from @color/ic_launcher_background.
    final inner = (size * 0.62).round();
    final scaled = img.copyResize(iconMark, width: inner, height: inner,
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

/// Makes the near-black backdrop around the wallet transparent. Flood-fills
/// from the image edges, so dark pixels inside the wallet are never touched.
/// Pixels at the boundary get partial alpha to keep the edge smooth.
img.Image _cutOutBackdrop(img.Image src) {
  const hard = 40; // at or below: backdrop, fully transparent
  const soft = 90; // between hard and soft: edge, partly transparent
  final out = src.convert(numChannels: 4);
  final w = out.width, h = out.height;
  int level(int x, int y) {
    final p = out.getPixel(x, y);
    return [p.r, p.g, p.b].map((v) => v.toInt()).reduce((a, b) => a > b ? a : b);
  }

  final seen = List<bool>.filled(w * h, false);
  final queue = <int>[];
  void visit(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h || seen[y * w + x]) return;
    seen[y * w + x] = true;
    queue.add(y * w + x);
  }

  for (var x = 0; x < w; x++) {
    visit(x, 0);
    visit(x, h - 1);
  }
  for (var y = 0; y < h; y++) {
    visit(0, y);
    visit(w - 1, y);
  }
  while (queue.isNotEmpty) {
    final i = queue.removeLast();
    final x = i % w, y = i ~/ w;
    final m = level(x, y);
    if (m <= hard) {
      out.setPixelRgba(x, y, 0, 0, 0, 0);
      visit(x + 1, y);
      visit(x - 1, y);
      visit(x, y + 1);
      visit(x, y - 1);
    } else if (m < soft) {
      // Edge pixel blended with black: recover its colour and fade it out.
      final a = (m - hard) / (soft - hard);
      final p = out.getPixel(x, y);
      int un(num c) => (c / a).round().clamp(0, 255);
      out.setPixelRgba(x, y, un(p.r), un(p.g), un(p.b), (a * 255).round());
    }
  }
  return out;
}
