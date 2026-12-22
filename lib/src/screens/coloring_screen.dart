import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../data/app_services.dart';
import '../data/character_repository.dart';
import '../data/coloring.dart';
import '../data/failures.dart';
import '../data/house_gifts.dart';
import '../data/korean.dart';
import '../data/sheet_printer.dart';
import '../drawing/sketch_task.dart';
import '../models/character_friend.dart';
import '../theme/bogle_theme.dart';
import '../theme/bogle_viewport.dart';
import '../widgets/bogle_dialog.dart';
import '../widgets/bogle_widgets.dart';
import '../widgets/parent_check.dart';
import '../widgets/top_bar.dart';
import 'create_studio_screen.dart';
import 'friend_screen.dart';

/// 색칠놀이: pictures that are only outlines — the child's own friends first,
/// then the ones the app ships with — to colour in the sketchbook, or for a
/// grown-up to print.
class ColoringScreen extends StatefulWidget {
  const ColoringScreen({
    super.key,
    required this.repository,
    this.printer = printSheet,
  });
  final CharacterRepository repository;
  final SheetPrinter printer;

  @override
  State<ColoringScreen> createState() => _ColoringScreenState();
}

class _ColoringScreenState extends State<ColoringScreen> {
  List<CharacterFriend> _friends = const [];
  String? _loadError;
  bool _opening = false;
  final _messages = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final friends = await widget.repository.fetchFriends();
      if (mounted) {
        setState(() {
          _friends = friends;
          _loadError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _loadError = failureMessage(error, '친구들의 도안을 불러오지 못했어요.'),
        );
      }
    }
  }

  void _tell(String message) => _messages.currentState
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _choose(ColoringPage page) async {
    final action = await showDialog<_PageAction>(
      context: context,
      builder: (context) => BogleDialog(
        title: page.title,
        width: 620,
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(context, _PageAction.print),
            icon: const Icon(Icons.print_rounded),
            label: const Text('출력하기'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, _PageAction.color),
            icon: const Icon(Icons.brush_rounded),
            label: const Text('색칠하기'),
          ),
        ],
        child: BogleDialogCard(child: ColoringPreview(page)),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _PageAction.color:
        await _color(page);
      case _PageAction.print:
        await _print(context, page);
    }
  }

  Future<void> _print(BuildContext context, ColoringPage page) async {
    if (!await askGrownUp(context) || !mounted) return;
    try {
      final sheet = await coloringSheet(page);
      try {
        await widget.printer(sheet, page.title);
      } finally {
        sheet.dispose();
      }
    } on PrintUnavailable catch (error) {
      if (mounted) _tell(error.message);
    } catch (_) {
      if (mounted) _tell('출력할 그림을 준비하지 못했어요. 다시 시도해 주세요.');
    }
  }

  Future<void> _color(ColoringPage page) async {
    if (_opening) return;
    _opening = true;
    ui.Image? sheet;
    try {
      final outline = sheet = await coloringSheet(page);
      if (!mounted) return;
      final draft = await openTaskDraft(
        AppServices.of(context).draftStore,
        document: page.document,
        page: coloringPageSize,
      );
      try {
        if (!mounted) return;
        await Navigator.of(context).push(
          bogleRoute<void>(
            CreateStudioScreen(
              repository: widget.repository,
              draft: draft,
              task: SketchTask(
                title: page.title,
                doneLabel: '색칠 끝내기',
                emptyMessage: '마음에 드는 색으로 먼저 색칠해 주세요.',
                outline: outline,
                onDone: (studio, ink) => _finish(studio, page, ink, outline),
              ),
            ),
          ),
        );
      } finally {
        draft.dispose();
      }
    } catch (_) {
      if (mounted) _tell('도안을 펼치지 못했어요. 다시 시도해 주세요.');
    } finally {
      _opening = false;
      // The page is still on its way out; let it finish with the picture.
      final used = sheet;
      if (used != null) {
        Future<void>.delayed(const Duration(seconds: 1), used.dispose);
      }
    }
  }

  /// All coloured in: hang it in a friend's house, or print it.
  Future<void> _finish(
    BuildContext studio,
    ColoringPage page,
    Uint8List ink,
    ui.Image outline,
  ) async {
    final services = AppServices.of(studio);
    final picture = await finishedColoring(ink, outline);
    if (!studio.mounted) return;
    final friend = await showDialog<CharacterFriend>(
      context: studio,
      builder: (context) => _DoneDialog(
        picture: picture,
        // The one on the page comes first.
        friends: [
          ..._friends.where((friend) => friend.id == page.friend?.id),
          ..._friends.where((friend) => friend.id != page.friend?.id),
        ],
        first: page.friend,
        onPrint: () => _printFinished(context, picture, page.title),
      ),
    );
    if (friend == null) return;
    await services.gifts.give(
      friend.id,
      HouseGift(
        wish: paintingWish,
        png: await trimmedDrawing(picture, longest: 640) ?? picture,
        at: DateTime.now(),
      ),
    );
    try {
      await widget.repository.addMemory(
        friend.id,
        '"${page.title}" 그림을 색칠해서 걸어 주었어요.',
      );
    } catch (_) {
      // The picture is on the wall either way.
    }
    if (!studio.mounted) return;
    await Navigator.of(studio).pushReplacement(
      bogleRoute<void>(
        FriendScreen(repository: widget.repository, friend: friend),
      ),
    );
  }

  Future<void> _printFinished(
    BuildContext dialog,
    Uint8List picture,
    String title,
  ) async {
    if (!await askGrownUp(dialog)) return;
    String? problem;
    try {
      final codec = await ui.instantiateImageCodec(picture);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      try {
        await widget.printer(image, title);
      } finally {
        image.dispose();
      }
    } on PrintUnavailable catch (error) {
      problem = error.message;
    } catch (_) {
      problem = '출력할 그림을 준비하지 못했어요. 다시 시도해 주세요.';
    }
    if (problem != null && dialog.mounted) {
      ScaffoldMessenger.maybeOf(
        dialog,
      )?.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) => withBogleBodyFont(
    context,
    font: bogleUiFont,
    ScaffoldMessenger(
      key: _messages,
      child: Scaffold(
        backgroundColor: BogleColors.cream,
        body: AmbientBackground(
          child: Column(
            children: [
              AppTopBar(
                key: const ValueKey('coloring-header'),
                repository: widget.repository,
                title: 'Coloring',
              ),
              Expanded(
                child: SafeArea(top: false, bottom: false, child: _body()),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _body() => LayoutBuilder(
    builder: (context, box) {
      final side = BogleViewport.horizontalInset(box.maxWidth);
      final columns = (box.maxWidth / 290).floor().clamp(2, 5);
      return CustomScrollView(
        key: const ValueKey('coloring-pages'),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 24, side, 0),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  BogleBackButton(
                    size: 56,
                    onTap: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 18),
                  const Expanded(
                    child: Text(
                      '어떤 그림을 색칠해 볼까?',
                      style: TextStyle(
                        fontFamily: bogleDisplayFont,
                        fontSize: 32,
                        height: 1.3,
                        color: BogleColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_friends.isNotEmpty) ...[
            _heading('내 친구 도안', side),
            _grid(
              [for (final friend in _friends) ColoringPage.ofFriend(friend)],
              side,
              columns,
            ),
          ] else if (_loadError case final error?)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 24, side, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    Flexible(child: Text(error)),
                    TextButton(onPressed: _load, child: const Text('다시 불러오기')),
                  ],
                ),
              ),
            ),
          _heading('보글 도안', side),
          _grid(bundledColoringPages, side, columns),
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: 32 + MediaQuery.paddingOf(context).bottom,
            ),
          ),
        ],
      );
    },
  );

  Widget _heading(String text, double side) => SliverPadding(
    padding: EdgeInsets.fromLTRB(side + 4, 26, side, 14),
    sliver: SliverToBoxAdapter(
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: const TextStyle(
            fontFamily: bogleDisplayFont,
            fontSize: 22,
            color: BogleColors.logo,
          ),
        ),
      ),
    ),
  );

  Widget _grid(List<ColoringPage> pages, double side, int columns) =>
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 20,
            crossAxisSpacing: 20,
            childAspectRatio: 1.12,
          ),
          itemCount: pages.length,
          itemBuilder: (context, i) =>
              _PageCard(page: pages[i], onTap: () => _choose(pages[i])),
        ),
      );
}

enum _PageAction { color, print }

class _PageCard extends StatelessWidget {
  const _PageCard({required this.page, required this.onTap});
  final ColoringPage page;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${page.title} 도안',
    excludeSemantics: true,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: figmaShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('coloring-${page.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
            child: Column(
              children: [
                Expanded(child: ColoringPreview(page)),
                const SizedBox(height: 8),
                Text(
                  page.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: bogleDisplayFont,
                    fontSize: 20,
                    height: 1.3,
                    color: BogleColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// A page's outlines, in the page's own proportions.
class ColoringPreview extends StatefulWidget {
  const ColoringPreview(this.page, {super.key});
  final ColoringPage page;
  @override
  State<ColoringPreview> createState() => _ColoringPreviewState();
}

class _ColoringPreviewState extends State<ColoringPreview> {
  late Future<ui.Image>? _outline = _trace();

  Future<ui.Image>? _trace() => switch (widget.page.friend) {
    final friend? => friendOutline(friend.assetPath),
    _ => null,
  };

  @override
  void didUpdateWidget(ColoringPreview old) {
    super.didUpdateWidget(old);
    if (old.page.id != widget.page.id ||
        old.page.friend?.assetPath != widget.page.friend?.assetPath) {
      _outline = _trace();
    }
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: coloringPageSize.aspectRatio,
    child: widget.page.friend == null
        ? SvgPicture.asset(
            widget.page.asset!,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          )
        : FutureBuilder(
            future: _outline,
            builder: (context, traced) => traced.hasError
                ? const Center(
                    child: Text(
                      '도안을 만들지 못했어요',
                      style: TextStyle(color: BogleColors.muted),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(8),
                    child: RawImage(
                      image: traced.data,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
          ),
  );
}

/// The finished page, and whose house it goes to.
class _DoneDialog extends StatefulWidget {
  const _DoneDialog({
    required this.picture,
    required this.friends,
    required this.first,
    required this.onPrint,
  });
  final Uint8List picture;
  final List<CharacterFriend> friends;
  final CharacterFriend? first;
  final Future<void> Function() onPrint;
  @override
  State<_DoneDialog> createState() => _DoneDialogState();
}

class _DoneDialogState extends State<_DoneDialog> {
  late String? _friend = widget.first?.id ?? widget.friends.firstOrNull?.id;

  CharacterFriend? get _chosen =>
      widget.friends.where((friend) => friend.id == _friend).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    return BogleDialog(
      title: '다 칠했어요!',
      subtitle: widget.friends.isEmpty ? null : '누구 집에 걸어 줄까요?',
      width: 640,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('더 칠하기'),
        ),
        TextButton.icon(
          onPressed: widget.onPrint,
          icon: const Icon(Icons.print_rounded),
          label: const Text('출력하기'),
        ),
        if (chosen != null)
          FilledButton.icon(
            key: const ValueKey('coloring-hang'),
            onPressed: () => Navigator.pop(context, chosen),
            icon: const Icon(Icons.home_rounded),
            label: Text('${particle(chosen.name, '이네', '네')} 집에 걸기'),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: Center(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: figmaShadow,
                ),
                child: Image.memory(
                  widget.picture,
                  fit: BoxFit.contain,
                  semanticLabel: '색칠한 그림',
                ),
              ),
            ),
          ),
          if (widget.friends.length > 1) ...[
            const SizedBox(height: 18),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.friends.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _friendTile(widget.friends[i]),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _friendTile(CharacterFriend friend) {
    final selected = friend.id == _friend;
    return Semantics(
      button: true,
      selected: selected,
      label: friend.name,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _friend = friend.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 96,
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
          decoration: BoxDecoration(
            color: selected ? BogleColors.blueSoft : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? BogleColors.logo : BogleColors.line,
              width: 2,
            ),
          ),
          child: Column(
            children: [
              Expanded(child: FriendArtwork(assetPath: friend.thumbnail)),
              const SizedBox(height: 4),
              Text(
                friend.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: bogleDisplayFont,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
