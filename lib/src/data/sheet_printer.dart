import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../theme/bogle_theme.dart';

/// Sends a page to the printer. Replaceable in tests.
typedef SheetPrinter = Future<void> Function(ui.Image picture, String title);

/// Printing isn't possible here; [message] says so to the grown-up.
class PrintUnavailable implements Exception {
  const PrintUnavailable(this.message);
  final String message;
}

const _channel = MethodChannel('bogle/print');

/// Opens the iPad's own print panel (AirPrint, or saving as a PDF) with one
/// A4 page of [picture].
Future<void> printSheet(ui.Image picture, String title) async {
  final page = await printablePage(picture, title);
  try {
    await _channel.invokeMethod<bool>('print', {'bytes': page, 'name': title});
  } on MissingPluginException {
    throw const PrintUnavailable('이 기기에서는 출력할 수 없어요.');
  } on PlatformException catch (error) {
    throw PrintUnavailable(error.message ?? '출력 화면을 열지 못했어요.');
  }
}

/// A4 lying down, at about 210 dpi.
const printPageSize = Size(2480, 1754);

/// The page as it is printed: the title and a line for the child's name
/// over the picture.
Future<Uint8List> printablePage(ui.Image picture, String title) async {
  const margin = 110.0, head = 150.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Offset.zero & printPageSize,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  TextPainter text(String text, double size, Color color) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: bogleDisplayFont,
        fontSize: size,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  );
  const nameLine = 460.0;
  final name = text('이름', 46, BogleColors.muted)..layout();
  final nameLeft = printPageSize.width - margin - nameLine - name.width - 24;
  name.paint(canvas, Offset(nameLeft, margin + 12));
  canvas.drawLine(
    Offset(printPageSize.width - margin - nameLine, margin + 66),
    Offset(printPageSize.width - margin, margin + 66),
    Paint()
      ..color = BogleColors.muted
      ..strokeWidth = 3,
  );
  text(title, 64, BogleColors.text)
    ..layout(maxWidth: nameLeft - margin - 40)
    ..paint(canvas, const Offset(margin, margin - 6));
  final room = Rect.fromLTRB(
    margin,
    margin + head,
    printPageSize.width - margin,
    printPageSize.height - margin,
  );
  final art = Size(picture.width * 1.0, picture.height * 1.0);
  canvas.drawImageRect(
    picture,
    Offset.zero & art,
    Alignment.center.inscribe(
      applyBoxFit(BoxFit.contain, art, room.size).destination,
      room,
    ),
    Paint()..filterQuality = FilterQuality.high,
  );
  final page = recorder.endRecording();
  final image = await page.toImage(
    printPageSize.width.round(),
    printPageSize.height.round(),
  );
  page.dispose();
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw const PrintUnavailable('출력할 그림을 준비하지 못했어요.');
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } finally {
    image.dispose();
  }
}
