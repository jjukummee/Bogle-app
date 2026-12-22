import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/local_store.dart';
import 'drawing_controller.dart';
import 'studio_draft.dart';

/// Something particular to draw in the sketchbook (a page to colour, a
/// present a friend asked for) instead of a new friend. The same studio and
/// tools; only the page, the title and what ✓ does change.
class SketchTask {
  const SketchTask({
    required this.title,
    required this.doneLabel,
    required this.emptyMessage,
    required this.onDone,
    this.outline,
  });

  /// In the top bar's pill.
  final String title;

  /// What ✓ does, read out with it.
  final String doneLabel;

  /// Said when ✓ is pressed on an empty page.
  final String emptyMessage;

  /// Black lines on white, laid over the ink to colour inside of.
  final ui.Image? outline;

  /// Takes the finished ink, a PNG of the page with a clear ground.
  final Future<void> Function(BuildContext context, Uint8List ink) onDone;
}

/// A page of its own for a [SketchTask], apart from the sketchbook's: broad
/// pens and bright colours, and no tidying of scribbles into shapes. What
/// was drawn before under [document] is still there.
Future<StudioDraft> openTaskDraft(
  LocalStore? store, {
  required String document,
  required Size page,
}) async {
  final draft = StudioDraft(store: store, document: document)
    ..slots[DrawingTool.pen] = 1
    ..savedColors = List.of(taskColors)
    ..color = taskColors.first;
  draft.widths[DrawingTool.pen] = [8, 18, 36];
  draft.widths[DrawingTool.marker] = [18, 32, 52];
  draft.drawing.configureShapes(enabled: false, snap: false, fill: false);
  await draft.ready;
  if (draft.pageSize.isEmpty) draft.pageSize = page;
  return draft;
}

const taskColors = [
  Color(0xFFFF728C),
  Color(0xFFFFA05C),
  Color(0xFFFFD257),
  Color(0xFF53BE94),
  Color(0xFF4D9DFF),
  Color(0xFF9A7BFF),
];

/// Only the lines of a black-on-white [sheet], filling the page: its white
/// is left clear for the colours underneath.
class OutlinePainter extends CustomPainter {
  const OutlinePainter(this.sheet);
  final ui.Image sheet;

  static const _lines = ColorFilter.matrix([
    0, 0, 0, 0, 0x17, //
    0, 0, 0, 0, 0x20, //
    0, 0, 0, 0, 0x33, //
    -1.1, 0, 0, 0, 280.5, //
  ]);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    sheet,
    Rect.fromLTWH(0, 0, sheet.width * 1.0, sheet.height * 1.0),
    Offset.zero & size,
    Paint()
      ..colorFilter = _lines
      ..filterQuality = FilterQuality.medium,
  );

  @override
  bool shouldRepaint(OutlinePainter old) => old.sheet != sheet;
}
