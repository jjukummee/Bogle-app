import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bogle_app/src/data/app_services.dart';
import 'package:bogle_app/src/data/coloring.dart';
import 'package:bogle_app/src/data/house_gifts.dart';
import 'package:bogle_app/src/data/local_store.dart';
import 'package:bogle_app/src/data/sheet_printer.dart';
import 'package:bogle_app/src/drawing/sketch_task.dart';
import 'package:bogle_app/src/screens/coloring_screen.dart';
import 'package:bogle_app/src/screens/create_studio_screen.dart';
import 'package:bogle_app/src/screens/friend_screen.dart';
import 'package:bogle_app/src/theme/bogle_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pictures are decoded on the real clock, the screens on the test's.
Future<void> settle(WidgetTester tester, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
    await settle(tester, 1);
  }
  await settle(tester, 4);
  expect(finder, findsWidgets);
}

Future<void> show(
  WidgetTester tester,
  AppServices services,
  Widget home, {
  Size size = const Size(1194, 834),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppServicesScope(
      services: services,
      child: MaterialApp(
        theme: buildBogleTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await settle(tester, 4);
}

/// Taps the right answer to the grown-up's question.
Future<void> answerGrownUp(WidgetTester tester, {bool right = true}) async {
  final asked = tester
      .widget<Text>(find.byKey(const ValueKey('parent-question')))
      .data!
      .split(' ');
  final a = int.parse(asked[0]), b = int.parse(asked[2]);
  await tester.tap(
    find.byKey(ValueKey('parent-answer-${right ? a * b : a * b + 1}')),
  );
  await tester.pump();
}

Future<Uint8List> pixels(ui.Image image) async =>
    (await image.toByteData())!.buffer.asUint8List();

void main() {
  test('a figure is traced as open lines, with its small dark eyes kept', () {
    // A 120 px orange square on clear ground with a dark 8 px eye.
    const w = 160;
    final art = Uint8List(w * w * 4);
    void fill(int left, int top, int size, List<int> color) {
      for (var y = top; y < top + size; y++) {
        for (var x = left; x < left + size; x++) {
          art.setAll((y * w + x) * 4, color);
        }
      }
    }

    fill(20, 20, 120, [255, 160, 90, 255]);
    fill(60, 60, 8, [40, 35, 50, 255]);
    final lines = outlinePixels((art, w, w));
    int alpha(int x, int y) => lines[(y * w + x) * 4 + 3];
    expect(alpha(20, 80), greaterThan(200), reason: 'the edge is a line');
    expect(alpha(100, 100), 0, reason: 'the inside is left to colour');
    expect(alpha(5, 5), 0, reason: 'outside is clear');
    expect(alpha(64, 64), greaterThan(200), reason: 'the eye stays');
  });

  testWidgets('every page is lines on white in the page\'s size', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final friends = await AppServices.local().characters.fetchFriends();
      for (final page in [
        ...bundledColoringPages,
        ColoringPage.ofFriend(friends.first),
      ]) {
        final sheet = await coloringSheet(page, scale: .5);
        expect((sheet.width, sheet.height), (560, 396), reason: page.id);
        final rgba = await pixels(sheet);
        var dark = 0;
        for (var i = 0; i < rgba.length; i += 4) {
          expect(rgba[i + 3], 255);
          if (rgba[i] < 128) dark++;
        }
        final share = dark / (rgba.length / 4);
        expect(share, inExclusiveRange(.005, .2), reason: page.id);
        sheet.dispose();
      }
    });
  });

  testWidgets('printing is a grown-up\'s: a wrong answer prints nothing', (
    tester,
  ) async {
    final services = AppServices.local();
    final printed = <String>[];
    await show(
      tester,
      services,
      ColoringScreen(
        repository: services.characters,
        printer: (picture, title) async => printed.add(title),
      ),
    );
    await tester.ensureVisible(find.text('뭉글이'));
    await tester.tap(find.text('뭉글이'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('출력하기'));
    await tester.pumpAndSettle();
    await answerGrownUp(tester, right: false);
    expect(find.text('다시 한번 풀어 주세요.'), findsOneWidget);
    expect(printed, isEmpty);
    await answerGrownUp(tester);
    for (var i = 0; i < 80 && printed.isEmpty; i++) {
      await settle(tester, 1);
    }
    expect(printed, ['뭉글이']);
  });

  testWidgets('a device that can\'t print says so', (tester) async {
    final services = AppServices.local();
    await show(
      tester,
      services,
      ColoringScreen(
        repository: services.characters,
        printer: (_, _) async =>
            throw const PrintUnavailable('이 기기에서는 출력할 수 없어요.'),
      ),
    );
    await tester.tap(find.text('뭉글이'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('출력하기'));
    await tester.pumpAndSettle();
    await answerGrownUp(tester);
    await until(tester, find.text('이 기기에서는 출력할 수 없어요.'));
  });

  testWidgets('a coloured page keeps its lines on top and is hung at home', (
    tester,
  ) async {
    final services = AppServices.local();
    await show(
      tester,
      services,
      ColoringScreen(repository: services.characters),
    );
    await tester.tap(find.text('뭉글이'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('색칠하기'));
    await until(tester, find.byKey(const ValueKey('studio-outline')));
    // The page, not a new friend: no photo mode and no ruled paper.
    expect(find.byKey(const ValueKey('studio-mode-switch')), findsNothing);
    expect(find.byTooltip('친구로 만들기'), findsNothing);
    final canvas = find.byKey(const ValueKey('drawing-canvas'));
    await tester.drag(canvas, const Offset(160, 40));
    await settle(tester, 4);
    await tester.tap(find.byKey(const ValueKey('studio-create')));
    await until(tester, find.byKey(const ValueKey('coloring-hang')));
    await tester.tap(find.byKey(const ValueKey('coloring-hang')));
    await until(tester, find.byType(FriendScreen));
    expect(find.byType(CreateStudioScreen), findsNothing);
    await until(tester, find.byKey(const ValueKey('room-gift-painting')));
    final gifts = await tester.runAsync(() => services.gifts.gifts('mungle'));
    expect(gifts!.single.wish.id, paintingWish.id);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a half-coloured page is there next time, apart from the '
      'sketchbook', (tester) async {
    final store = MemoryStore();
    await tester.runAsync(() async {
      final first = await openTaskDraft(
        store,
        document: 'coloring-sea',
        page: coloringPageSize,
      );
      first.drawing
        ..begin(
          const Offset(200, 200),
          taskColors.first,
          18,
          first.tool,
          inputScale: 1,
        )
        ..extend(const Offset(300, 240))
        ..end();
      await first.flush();
      first.dispose();
      final again = await openTaskDraft(
        store,
        document: 'coloring-sea',
        page: coloringPageSize,
      );
      expect(again.drawing.hasInk, isTrue);
      expect(again.pageSize, coloringPageSize);
      again.dispose();
      expect(await store.read('sketchbook'), isNull);
    });
  });

  testWidgets('the pages fit a small window with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final services = AppServices.local();
    await show(
      tester,
      services,
      ColoringScreen(repository: services.characters),
      size: const Size(744, 600),
    );
    await tester.ensureVisible(find.text('뭉글이'));
    await tester.pump();
    await tester.tap(find.text('뭉글이'));
    await tester.pumpAndSettle();
    expect(find.text('색칠하기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
