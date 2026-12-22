import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/house_gifts.dart';
import '../../theme/bogle_theme.dart';
import 'house_widgets.dart';
import 'room_scene.dart';

/// Where a drawing stands: its middle across the room, how far its foot is
/// below the floor line, and the space it gets, in the 1194 × 834 frame.
typedef _Spot = ({double x, double foot, Size box});

/// The furniture a child has drawn, standing about the room behind the
/// friend: the newest of each kind.
class RoomGifts extends StatelessWidget {
  const RoomGifts({
    super.key,
    required this.gifts,
    required this.lightsOff,
    required this.onTap,
  });
  final List<HouseGift> gifts;
  final bool lightsOff;
  final void Function(HouseGift) onTap;

  static const _spots = <String, _Spot>{
    'umbrella': (x: 318, foot: 62, box: Size(112, 168)),
    'lamp': (x: 880, foot: 66, box: Size(120, 196)),
    'bed': (x: 1050, foot: 112, box: Size(214, 150)),
    'surprise': (x: 150, foot: 262, box: Size(136, 124)),
    'cake': (x: 322, foot: 246, box: Size(122, 118)),
    'ball': (x: 868, foot: 238, box: Size(92, 92)),
    'painting': (x: 1050, foot: 276, box: Size(196, 142)),
  };

  /// The newest gift of each kind, from the back of the room to the front.
  static List<HouseGift> shown(List<HouseGift> gifts) {
    final newest = <String, HouseGift>{
      for (final gift in gifts)
        if (_spots.containsKey(gift.wish.id)) gift.wish.id: gift,
    };
    return newest.values.toList()..sort(
      (a, b) => _spots[a.wish.id]!.foot.compareTo(_spots[b.wish.id]!.foot),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = RoomLayout(box.biggest);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final gift in shown(gifts))
            _place(context, gift, _spots[gift.wish.id]!, room),
        ],
      );
    },
  );

  Widget _place(
    BuildContext context,
    HouseGift gift,
    _Spot spot,
    RoomLayout room,
  ) {
    final s = room.s, width = spot.box.width * s, height = spot.box.height * s;
    final picture = Image.memory(
      gift.png,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
    final lamp = gift.wish.id == 'lamp';
    Widget item = switch (gift.wish.id) {
      'painting' => _Framed(scale: s, child: picture),
      _ => picture,
    };
    if (lightsOff && !lamp) {
      // The room's own dark, over the drawing alone.
      item = ColorFiltered(
        colorFilter: const ColorFilter.mode(
          Color(0x69000000),
          BlendMode.srcATop,
        ),
        child: item,
      );
    }
    return Positioned(
      key: ValueKey('room-gift-${gift.wish.id}'),
      left: spot.x * room.sx - width / 2,
      top: room.floor + spot.foot * s - height,
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // A lamp the child drew is what lights the room at night.
          if (lamp && lightsOff)
            Positioned(
              left: -height * .7,
              right: -height * .7,
              top: -height * .55,
              bottom: -height * .15,
              child: const IgnorePointer(
                child: DecoratedBox(
                  key: ValueKey('lamp-glow'),
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [Color(0x99FFE9A8), Color(0x00FFE9A8)],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: _PopIn(
              // A new drawing of the same thing pops in afresh.
              key: ValueKey(gift.at),
              child: Semantics(
                button: true,
                label: '내가 그려 준 ${gift.wish.thing}',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(gift),
                  child: item,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PopIn extends StatelessWidget {
  const _PopIn({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 620),
          curve: Curves.elasticOut,
          builder: (context, t, child) => Transform.scale(
            scale: math.max(0, t),
            alignment: Alignment.bottomCenter,
            child: child,
          ),
          child: child,
        );
}

/// A coloured page in a wooden frame like the window's.
class _Framed extends StatelessWidget {
  const _Framed({required this.scale, required this.child});
  final double scale;
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: 1120 / 792,
      child: Container(
        padding: EdgeInsets.all(3 * scale),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8 * scale),
          border: Border.all(color: const Color(0xFFB08361), width: 7 * scale),
          boxShadow: figmaShadow,
        ),
        child: child,
      ),
    ),
  );
}

/// What the friend would like the child to draw today.
class WishCard extends StatelessWidget {
  const WishCard({
    super.key,
    required this.name,
    required this.text,
    required this.onDraw,
  });
  final String name;
  final String text;
  final VoidCallback? onDraw;

  static const width = 232.0;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: houseCard(),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$name의 부탁',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: bogleDisplayFont,
            fontSize: 18,
            height: 1.4,
            color: BogleColors.logo,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          text,
          style: const TextStyle(
            fontFamily: bogleUiFont,
            fontSize: 15,
            height: 1.45,
            fontWeight: FontWeight.w600,
            letterSpacing: -.3,
            color: BogleColors.text,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('wish-draw'),
          onPressed: onDraw,
          icon: const Icon(Icons.brush_rounded, size: 18),
          label: const Text('그려 줄게'),
          style: FilledButton.styleFrom(
            backgroundColor: BogleColors.logo,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 46),
            textStyle: const TextStyle(
              fontFamily: bogleDisplayFont,
              fontSize: 18,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    ),
  );
}
