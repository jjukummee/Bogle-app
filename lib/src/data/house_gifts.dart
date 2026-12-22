import 'dart:convert';
import 'dart:typed_data';

import 'friend_talk.dart';
import 'local_store.dart';

/// Something a friend asks the child to draw for its house. Lines come in
/// the three registers of [FriendTalk] (casual, polite, ~지요).
class Wish {
  const Wish({
    required this.id,
    required this.thing,
    required this.ask,
    required this.recall,
  });
  final String id;

  /// What to draw: "등불".
  final String thing;
  final (String, String, String) ask;

  /// What the friend says about it on a later day.
  final (String, String, String) recall;
}

const wishes = [
  Wish(
    id: 'lamp',
    thing: '등불',
    ask: (
      '밤이 되면 조금 무서워. 등불을 그려 줄래?',
      '밤이 되면 조금 무서워요. 등불을 그려 주실래요?',
      '밤에는 등불이 있으면 좋겠지요. 하나 그려 줄래요?',
    ),
    recall: (
      '네가 그려 준 등불 덕분에 어젯밤은 안 무서웠어!',
      '그려 준 등불 덕분에 어젯밤은 안 무서웠어요!',
      '그려 준 등불 덕분에 어젯밤은 하나도 안 무서웠지요!',
    ),
  ),
  Wish(
    id: 'bed',
    thing: '침대',
    ask: (
      '바닥에서 자니까 등이 콕콕해. 침대를 그려 줄래?',
      '바닥에서 자니까 등이 콕콕해요. 침대를 그려 주실래요?',
      '푹신한 침대가 있으면 잠이 솔솔 오겠지요. 그려 줄래요?',
    ),
    recall: (
      '네가 그려 준 침대에서 푹 잤어. 좋은 꿈도 꿨어!',
      '그려 준 침대에서 푹 잤어요. 좋은 꿈도 꿨어요!',
      '그려 준 침대에서 푹 잤지요. 좋은 꿈도 꿨지요!',
    ),
  ),
  Wish(
    id: 'umbrella',
    thing: '우산',
    ask: (
      '비 오는 날에도 산책하고 싶어. 우산을 그려 줄래?',
      '비 오는 날에도 산책하고 싶어요. 우산을 그려 주실래요?',
      '비 오는 날 산책에는 우산이 있어야지요. 그려 줄래요?',
    ),
    recall: (
      '비가 와도 걱정 없어. 네가 그려 준 우산이 있잖아!',
      '비가 와도 걱정 없어요. 그려 준 우산이 있으니까요!',
      '비가 와도 걱정 없지요. 그려 준 우산이 있지요!',
    ),
  ),
  Wish(
    id: 'cake',
    thing: '케이크',
    ask: (
      '친구들이랑 파티를 열고 싶어. 케이크를 그려 줄래?',
      '친구들이랑 파티를 열고 싶어요. 케이크를 그려 주실래요?',
      '파티에는 케이크가 있어야지요. 하나 그려 줄래요?',
    ),
    recall: (
      '네가 그려 준 케이크, 아까워서 한 입씩 아껴 먹고 있어!',
      '그려 준 케이크, 아까워서 한 입씩 아껴 먹고 있어요!',
      '그려 준 케이크, 아까워서 한 입씩 아껴 먹고 있지요!',
    ),
  ),
  Wish(
    id: 'ball',
    thing: '공',
    ask: (
      '집에서도 신나게 놀고 싶어. 공을 그려 줄래?',
      '집에서도 신나게 놀고 싶어요. 공을 그려 주실래요?',
      '통통 튀는 공이 있으면 신나겠지요. 그려 줄래요?',
    ),
    recall: (
      '네가 그려 준 공으로 매일 놀아. 통통통!',
      '그려 준 공으로 매일 놀아요. 통통통!',
      '그려 준 공으로 매일 놀지요. 통통통!',
    ),
  ),
];

/// Once everything above is in the house: whatever the child likes.
const surpriseWish = Wish(
  id: 'surprise',
  thing: '깜짝 선물',
  ask: (
    '오늘은 네가 주고 싶은 걸 그려 줄래? 뭘지 궁금해!',
    '오늘은 주고 싶은 걸 그려 주실래요? 뭘지 궁금해요!',
    '오늘은 깜짝 선물이 궁금하지요. 아무거나 그려 줄래요?',
  ),
  recall: (
    '네가 준 깜짝 선물, 매일 들여다보고 있어!',
    '깜짝 선물, 매일 들여다보고 있어요!',
    '깜짝 선물은 매일 들여다봐도 좋지요!',
  ),
);

/// A coloured page hung in the house. Not asked for; the child brings it.
const paintingWish = Wish(
  id: 'painting',
  thing: '색칠한 그림',
  ask: ('', '', ''),
  recall: (
    '네가 색칠해 준 그림을 보고 있으면 기분이 좋아져!',
    '색칠해 준 그림을 보고 있으면 기분이 좋아져요!',
    '색칠해 준 그림을 보고 있으면 기분이 좋지요!',
  ),
);

const _thanks = (
  '우와, 나 주려고 그린 거야? 정말 고마워! 오래오래 간직할게.',
  '우와, 저 주려고 그린 거예요? 정말 고마워요! 오래오래 간직할게요.',
  '우와, 이런 멋진 선물은 처음이지요! 정말 고마워요.',
);

String _in(Register register, (String, String, String) line) =>
    switch (register) {
      Register.casual => line.$1,
      Register.polite => line.$2,
      Register.jiyo => line.$3,
    };

extension WishLines on Wish {
  String askIn(Register register) => _in(register, ask);
  String recallIn(Register register) => _in(register, recall);
}

String thanksIn(Register register) => _in(register, _thanks);

Wish? wishById(String id) {
  for (final wish in [...wishes, surpriseWish, paintingWish]) {
    if (wish.id == id) return wish;
  }
  return null;
}

/// A drawing the child gave a friend, kept in its house.
class HouseGift {
  HouseGift({
    required this.wish,
    required this.png,
    required this.at,
    this.thanked = false,
  });
  final Wish wish;
  final Uint8List png;
  final DateTime at;

  /// The friend has said thank you for it.
  final bool thanked;

  HouseGift _thanked() =>
      HouseGift(wish: wish, png: png, at: at, thanked: true);

  Map<String, Object?> toJson() => {
    'wish': wish.id,
    'png': base64Encode(png),
    'at': at.toIso8601String(),
    'thanked': thanked,
  };

  static HouseGift? fromJson(Map json) {
    final wish = wishById(json['wish'] as String);
    if (wish == null) return null;
    return HouseGift(
      wish: wish,
      png: base64Decode(json['png'] as String),
      at: DateTime.parse(json['at'] as String),
      thanked: json['thanked'] == true,
    );
  }
}

/// What every friend has been given, on this iPad.
class GiftBook {
  GiftBook({this.store});
  final LocalStore? store;

  static String documentFor(String friendId) =>
      'gifts-${Uri.encodeComponent(friendId)}';

  /// A present still being drawn for the friend.
  static String sketchFor(String friendId) =>
      'present-${Uri.encodeComponent(friendId)}';

  /// The newest are kept once there are more than this.
  static const limit = 40;

  final _gifts = <String, List<HouseGift>>{};
  final _recalled = <String, String>{};
  Future<void> _queue = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _queue.then((_) => action());
    _queue = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<List<HouseGift>> _load(String id) async {
    if (_gifts[id] case final known?) return known;
    final saved = await readDocument(store, documentFor(id), (value) {
      final doc = value as Map;
      return (
        [
          for (final row in doc['gifts'] as List)
            ?HouseGift.fromJson(row as Map),
        ],
        doc['recalled'] as String?,
      );
    });
    if (saved?.$2 case final day?) _recalled[id] = day;
    return _gifts[id] = saved?.$1 ?? [];
  }

  Future<void> _save(String id, List<HouseGift> gifts) async {
    await store?.write(documentFor(id), {
      'gifts': [for (final gift in gifts) gift.toJson()],
      'recalled': _recalled[id],
    });
    _gifts[id] = gifts;
  }

  /// Everything [friendId] was given, oldest first.
  Future<List<HouseGift>> gifts(String friendId) =>
      _serial(() async => List.of(await _load(friendId)));

  Future<void> give(String friendId, HouseGift gift) => _serial(() async {
    final gifts = [...await _load(friendId), gift];
    await _save(
      friendId,
      gifts.length > limit ? gifts.sublist(gifts.length - limit) : gifts,
    );
  });

  /// What the friend would like today. One a day, so there is something to
  /// come back for: null once today's has been drawn. Friends start at
  /// different places in the list, so they don't all ask for the same.
  Future<Wish?> wishFor(String friendId, DateTime now) => _serial(() async {
    final asked = [
      for (final gift in await _load(friendId))
        if (gift.wish.id != paintingWish.id) gift,
    ];
    if (asked.any((gift) => _day(gift.at) == _day(now))) return null;
    final given = {for (final gift in asked) gift.wish.id};
    final start = friendId.codeUnits.fold(0, (a, b) => a + b);
    for (var i = 0; i < wishes.length; i++) {
      final wish = wishes[(start + i) % wishes.length];
      if (!given.contains(wish.id)) return wish;
    }
    return surpriseWish;
  });

  /// What the friend has to say about its gifts on coming in: thanks for a
  /// new one, or once a day a word about one from an earlier day.
  Future<String?> welcome(String friendId, Register register, DateTime now) =>
      _serial(() async {
        final gifts = await _load(friendId);
        if (gifts.any((gift) => !gift.thanked)) {
          await _save(friendId, [
            for (final gift in gifts) gift.thanked ? gift : gift._thanked(),
          ]);
          return thanksIn(register);
        }
        final today = _day(now);
        final earlier = gifts.where((gift) => _day(gift.at) != today);
        if (earlier.isEmpty || _recalled[friendId] == today) return null;
        _recalled[friendId] = today;
        await _save(friendId, gifts);
        return earlier.last.wish.recallIn(register);
      });

  static String _day(DateTime t) => '${t.year}-${t.month}-${t.day}';
}
