import 'dart:convert';
import 'dart:typed_data';

import 'package:bogle_app/src/data/app_services.dart';
import 'package:bogle_app/src/data/friend_talk.dart';
import 'package:bogle_app/src/data/house_gifts.dart';
import 'package:bogle_app/src/data/local_store.dart';
import 'package:bogle_app/src/models/character_friend.dart';
import 'package:bogle_app/src/screens/create_studio_screen.dart';
import 'package:bogle_app/src/screens/friend_screen.dart';
import 'package:bogle_app/src/screens/house/house_widgets.dart';
import 'package:bogle_app/src/screens/house/room_gifts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'coloring_test.dart' show settle, show, until;

/// A 1 × 1 PNG.
final Uint8List dot = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQ'
  'DwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

HouseGift gift(Wish wish, DateTime at, {bool thanked = true}) =>
    HouseGift(wish: wish, png: dot, at: at, thanked: thanked);

void main() {
  final today = DateTime(2026, 12, 22, 14);
  DateTime day(int n) => today.add(Duration(days: n));

  test('a friend asks for one thing a day, then for a surprise', () async {
    final book = GiftBook();
    final asked = <String>[];
    for (var n = 0; n < wishes.length; n++) {
      final wish = (await book.wishFor('mungle', day(n)))!;
      asked.add(wish.id);
      await book.give('mungle', gift(wish, day(n)));
      expect(await book.wishFor('mungle', day(n)), isNull);
    }
    expect(asked.toSet(), {for (final wish in wishes) wish.id});
    expect(await book.wishFor('mungle', day(9)), surpriseWish);
  });

  test(
    'a coloured page is a present of its own, not the day\'s wish',
    () async {
      final book = GiftBook();
      await book.give('mungle', gift(paintingWish, today, thanked: false));
      expect(await book.wishFor('mungle', today), isNotNull);
      expect(
        await book.welcome('mungle', Register.casual, today),
        thanksIn(Register.casual),
      );
      expect(await book.welcome('mungle', Register.casual, today), isNull);
    },
  );

  test('yesterday\'s present is remembered once a day, and kept', () async {
    final store = MemoryStore();
    final lamp = wishById('lamp')!;
    await GiftBook(store: store).give('dduchi', gift(lamp, today));
    final later = GiftBook(store: store); // the app opened again
    expect(await later.welcome('dduchi', Register.polite, today), isNull);
    expect(
      await later.welcome('dduchi', Register.polite, day(1)),
      lamp.recallIn(Register.polite),
    );
    expect(await later.welcome('dduchi', Register.polite, day(1)), isNull);
    expect((await later.gifts('dduchi')).single.png, dot);
    expect(await later.gifts('mungle'), isEmpty);
  });

  test('the room shows the newest of each kind', () {
    final lamp = wishById('lamp')!, ball = wishById('ball')!;
    final newest = gift(lamp, day(3));
    final shown = RoomGifts.shown([
      gift(lamp, today),
      gift(ball, day(1)),
      newest,
    ]);
    expect(shown, hasLength(2));
    expect(shown.first, same(newest));
  });

  testWidgets('what the friend asked for is drawn, given and thanked for', (
    tester,
  ) async {
    final services = AppServices.local();
    late CharacterFriend friend;
    await tester.runAsync(() async {
      friend = (await services.characters.fetchFriends()).first;
    });
    await show(
      tester,
      services,
      FriendScreen(
        repository: services.characters,
        friend: friend,
        clock: () => today,
      ),
    );
    await until(tester, find.byType(WishCard));
    await tester.tap(find.byKey(const ValueKey('wish-draw')));
    await until(tester, find.byType(CreateStudioScreen));
    expect(find.textContaining('그려 주기'), findsOneWidget);
    // Nothing is handed over from an empty page.
    await tester.drag(
      find.byKey(const ValueKey('drawing-canvas')),
      const Offset(150, 60),
    );
    await settle(tester, 4);
    await tester.tap(find.byKey(const ValueKey('studio-create')));
    await until(tester, find.byType(RoomGifts));
    expect(find.byType(WishCard), findsNothing, reason: 'one a day');
    final bubble = tester
        .widget<Text>(find.byKey(const ValueKey('house-bubble')))
        .data!
        .replaceAll('\u2060', '');
    expect(
      Register.values.map(thanksIn).any((line) => line.startsWith(bubble[0])),
      isTrue,
    );
    final memories = await tester.runAsync(
      () => services.characters.fetchMemories(friend.id),
    );
    expect(memories!.last, contains('선물했어요'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('asleep, it asks for nothing and only its lamp is lit', (
    tester,
  ) async {
    final services = AppServices.local();
    late CharacterFriend friend;
    await tester.runAsync(() async {
      friend = (await services.characters.fetchFriends()).first;
      await services.gifts.give(friend.id, gift(wishById('lamp')!, today));
    });
    await show(
      tester,
      services,
      FriendScreen(
        repository: services.characters,
        friend: friend,
        clock: () => DateTime(2026, 12, 23, 23),
      ),
    );
    await until(tester, find.byKey(const ValueKey('lamp-glow')));
    expect(find.byType(WishCard), findsNothing);
    expect(find.byType(NamePlate), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
}
