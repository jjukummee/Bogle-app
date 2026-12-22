import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/character_friend.dart';
import '../util/art_cache.dart';
import 'art_source.dart';

/// A colouring sheet, lying down like A4, so what is coloured on screen is
/// what comes out of the printer.
const coloringPageSize = Size(1120, 792);

/// A picture that is only outlines, to colour in the sketchbook or on
/// paper: one the app ships with, or one of the child's own friends.
class ColoringPage {
  const ColoringPage.bundled({
    required this.id,
    required this.title,
    required String this.asset,
  }) : friend = null;

  ColoringPage.ofFriend(CharacterFriend this.friend)
    : id = 'friend-${friend.id}',
      title = friend.name,
      asset = null;

  final String id;
  final String title;
  final String? asset;
  final CharacterFriend? friend;

  /// Where the half-coloured page is kept, so it can be picked up later.
  String get document => documentFor(id);
  static String documentFor(String id) => 'coloring-${Uri.encodeComponent(id)}';
}

const bundledColoringPages = [
  ColoringPage.bundled(
    id: 'house',
    title: '숲속 작은 집',
    asset: 'assets/coloring/house.svg',
  ),
  ColoringPage.bundled(
    id: 'sea',
    title: '바닷속 친구들',
    asset: 'assets/coloring/sea.svg',
  ),
  ColoringPage.bundled(
    id: 'cake',
    title: '생일 파티',
    asset: 'assets/coloring/cake.svg',
  ),
  ColoringPage.bundled(
    id: 'space',
    title: '우주 여행',
    asset: 'assets/coloring/space.svg',
  ),
  ColoringPage.bundled(
    id: 'garden',
    title: '나비 꽃밭',
    asset: 'assets/coloring/garden.svg',
  ),
  ColoringPage.bundled(
    id: 'rain',
    title: '비 오는 날',
    asset: 'assets/coloring/rain.svg',
  ),
];

/// [page] as black lines on white paper, [scale] times [coloringPageSize].
/// Lay it over the colours with [BlendMode.multiply]: the white lets them
/// through and the lines stay on top.
Future<ui.Image> coloringSheet(ColoringPage page, {double scale = 2}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(scale)
    ..drawRect(
      Offset.zero & coloringPageSize,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  if (page.friend case final friend?) {
    final outline = await friendOutline(friend.assetPath);
    final art = Size(outline.width.toDouble(), outline.height.toDouble());
    final room = (Offset.zero & coloringPageSize).deflate(56);
    final fitted = applyBoxFit(BoxFit.contain, art, room.size).destination;
    canvas.drawImageRect(
      outline,
      Offset.zero & art,
      Alignment.center.inscribe(fitted, room),
      Paint()..filterQuality = FilterQuality.medium,
    );
  } else {
    final info = await vg.loadPicture(SvgAssetLoader(page.asset!), null);
    try {
      canvas
        ..scale(
          coloringPageSize.width / info.size.width,
          coloringPageSize.height / info.size.height,
        )
        ..drawPicture(info.picture);
    } finally {
      info.picture.dispose();
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (coloringPageSize.width * scale).round(),
      (coloringPageSize.height * scale).round(),
    );
  } finally {
    picture.dispose();
  }
}

/// The finished page: the child's colours ([ink], a PNG the size of the
/// page) under the outlines of [sheet], on white paper.
Future<Uint8List> finishedColoring(Uint8List ink, ui.Image sheet) async {
  final colors = await _decode(ink);
  try {
    const scale = 1.5;
    final size = coloringPageSize * scale;
    final to = Offset.zero & size;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..drawRect(to, Paint()..color = const Color(0xFFFFFFFF))
      ..drawImageRect(
        colors,
        Rect.fromLTWH(0, 0, colors.width * 1.0, colors.height * 1.0),
        to,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..drawImageRect(
        sheet,
        Rect.fromLTWH(0, 0, sheet.width * 1.0, sheet.height * 1.0),
        to,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..blendMode = BlendMode.multiply,
      );
    return await _toPng(recorder, size.width.round(), size.height.round());
  } finally {
    colors.dispose();
  }
}

/// The child's drawing cut down to what was drawn, no longer than
/// [longest], to stand in a room. Null when nothing is visible.
Future<Uint8List?> trimmedDrawing(Uint8List ink, {double longest = 420}) async {
  final image = await _decode(ink);
  try {
    final rgba = await image.toByteData();
    if (rgba == null) return null;
    final bounds = await compute(_inkBounds, (
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      image.width,
    ));
    if (bounds == null) return null;
    final (left, top, right, bottom) = bounds;
    final from = Rect.fromLTRB(left * 1.0, top * 1.0, right + 1.0, bottom + 1);
    final scale = math.min(1.0, longest / from.longestSide);
    final width = math.max(1, (from.width * scale).round());
    final height = math.max(1, (from.height * scale).round());
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      from,
      Rect.fromLTWH(0, 0, width * 1.0, height * 1.0),
      Paint()..filterQuality = FilterQuality.medium,
    );
    return await _toPng(recorder, width, height);
  } finally {
    image.dispose();
  }
}

(int, int, int, int)? _inkBounds((Uint8List, int) picture) {
  final (rgba, w) = picture;
  var left = w, top = -1, right = -1, bottom = -1;
  for (var i = 3, at = 0; i < rgba.length; i += 4, at++) {
    if (rgba[i] < 8) continue;
    final x = at % w, y = at ~/ w;
    if (top < 0) top = y;
    if (x < left) left = x;
    if (x > right) right = x;
    bottom = y;
  }
  return right < 0 ? null : (left, top, right, bottom);
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> _toPng(ui.PictureRecorder recorder, int w, int h) async {
  final picture = recorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(w, h);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('Could not encode picture');
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image?.dispose();
    picture.dispose();
  }
}

// ---- Outlines of a friend ----------------------------------------------

final _outlines = ArtCache<String, Future<ui.Image>>(12);

/// The outlines of a friend's artwork: dark lines on a clear ground. Traced
/// on the iPad from the artwork itself, so every friend a child makes has
/// its own colouring page without asking the character service for one.
Future<ui.Image> friendOutline(String path) async {
  final made = _outlines[path] ??= _trace(path);
  try {
    return await made;
  } catch (_) {
    _outlines.remove(path); // read again next time
    rethrow;
  }
}

/// The longer side a friend is traced at.
const _traceSize = 1000.0;

Future<ui.Image> _trace(String path) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // Air around the figure, so a line at its very edge isn't cut.
  const air = 12.0;
  late final Size size;
  if (isSvgArt(path)) {
    final info = await vg.loadPicture(artSvgLoader(path), null);
    final scale = _traceSize / info.size.longestSide;
    size = info.size * scale;
    canvas
      ..translate(air, air)
      ..scale(scale)
      ..drawPicture(info.picture);
    info.picture.dispose();
  } else {
    final image = await _decode(await loadArtBytes(path));
    final art = Size(image.width * 1.0, image.height * 1.0);
    size = art * (_traceSize / art.longestSide);
    canvas.drawImageRect(
      image,
      Offset.zero & art,
      const Offset(air, air) & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    image.dispose();
  }
  final w = (size.width + air * 2).ceil(), h = (size.height + air * 2).ceil();
  final picture = recorder.endRecording();
  final flat = await picture.toImage(w, h);
  picture.dispose();
  final rgba = await flat.toByteData();
  flat.dispose();
  if (rgba == null) throw StateError('Could not read artwork');
  final lines = await compute(outlinePixels, (
    rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
    w,
    h,
  ));
  final buffer = await ui.ImmutableBuffer.fromUint8List(lines);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: w,
    height: h,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

/// Lines where neighbouring colours differ (premultiplied RGBA in and out).
/// Small dark parts such as eyes stay filled in, which keeps the face
/// looking like the friend; large dark parts are left open to colour.
@visibleForTesting
Uint8List outlinePixels((Uint8List, int, int) picture) {
  final (rgba, w, h) = picture;
  final n = w * h;
  final soft = _blur(_blur(rgba, w, h, 4), w, h, 4);

  final dark = Uint8List(n);
  var figure = 0;
  for (var i = 0; i < n; i++) {
    final a = rgba[i * 4 + 3];
    if (a < 128) continue;
    figure++;
    final brightest = math.max(
      rgba[i * 4],
      math.max(rgba[i * 4 + 1], rgba[i * 4 + 2]),
    );
    if (brightest < 84) dark[i] = 1;
  }
  _dropParts(dark, w, h, keep: (area) => area < figure * .02);

  // A step in colour or in see-through-ness, across two pixels either way.
  const step = 2, threshold = 22;
  final edge = Uint8List(n);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final left = (y * w + x - 1) * 4, up = ((y - 1) * w + x) * 4;
      for (var c = 0; c < 4; c++) {
        if ((soft[left + c] - soft[left + step * 4 + c]).abs() > threshold ||
            (soft[up + c] - soft[up + step * w * 4 + c]).abs() > threshold) {
          edge[y * w + x] = 1;
          break;
        }
      }
    }
  }
  // Specks of texture are not something to colour round.
  _dropParts(edge, w, h, keep: (area) => area > 60);

  final mask = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (edge[i] == 1 || dark[i] == 1) mask[i] = 255;
  }
  // Blurring and cutting low both thickens the line and rounds it off.
  final wide = _blur(_blur(mask, w, h, 1, radius: 3), w, h, 1, radius: 1);
  final out = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    final a = ((wide[i] - 34) * 255 / 50).round().clamp(0, 255);
    out[i * 4] = 0x17 * a ~/ 255;
    out[i * 4 + 1] = 0x20 * a ~/ 255;
    out[i * 4 + 2] = 0x33 * a ~/ 255;
    out[i * 4 + 3] = a;
  }
  return out;
}

/// Box blur of [channels] interleaved bytes.
Uint8List _blur(
  Uint8List source,
  int w,
  int h,
  int channels, {
  int radius = 1,
}) {
  Uint8List pass(Uint8List from, int length, int lines, int next, int line) {
    final to = Uint8List(from.length);
    final span = radius * 2 + 1;
    for (var l = 0; l < lines; l++) {
      for (var c = 0; c < channels; c++) {
        final start = l * line + c;
        int at(int i) => from[start + i.clamp(0, length - 1) * next];
        var sum = 0;
        for (var i = -radius; i <= radius; i++) {
          sum += at(i);
        }
        for (var i = 0; i < length; i++) {
          to[start + i * next] = sum ~/ span;
          sum += at(i + radius + 1) - at(i - radius);
        }
      }
    }
    return to;
  }

  final across = pass(source, w, h, channels, w * channels);
  return pass(across, h, w, w * channels, channels);
}

/// Clears the connected parts of [mask] whose area isn't worth [keep]ing.
void _dropParts(
  Uint8List mask,
  int w,
  int h, {
  required bool Function(int area) keep,
}) {
  final seen = Uint8List(mask.length);
  final part = <int>[];
  for (var i = 0; i < mask.length; i++) {
    if (mask[i] == 0 || seen[i] == 1) continue;
    part
      ..clear()
      ..add(i);
    seen[i] = 1;
    for (var k = 0; k < part.length; k++) {
      final p = part[k], x = p % w, y = p ~/ w;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final q = ny * w + nx;
          if (mask[q] == 0 || seen[q] == 1) continue;
          seen[q] = 1;
          part.add(q);
        }
      }
    }
    if (keep(part.length)) continue;
    for (final p in part) {
      mask[p] = 0;
    }
  }
}
