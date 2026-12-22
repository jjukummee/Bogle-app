part of '../friend_screen.dart';

// What the friend asks the child to draw, and what it does with it.

extension on _FriendScreenState {
  /// Reads the house's presents and today's wish. Returns what the friend
  /// says about its presents on coming in, if anything.
  Future<String?> _loadGifts({required bool asleep}) async {
    final friend = _friend.id;
    try {
      final gifts = await _giftBook.gifts(friend);
      final wish = await _giftBook.wishFor(friend, _now());
      final welcome = asleep
          ? null
          : await _giftBook.welcome(friend, _talk.register, _now());
      if (!mounted || _friend.id != friend) return null;
      _update(() {
        _gifts = gifts;
        _wish = wish;
      });
      return welcome;
    } catch (error) {
      if (mounted) _tell(failureMessage(error, '그려 준 선물을 불러오지 못했어요.'));
      return null;
    }
  }

  /// The sketchbook opens for [wish]; what is drawn there comes back into
  /// the room.
  Future<void> _drawGift(Wish wish) async {
    if (_drawingGift) return;
    _update(() {
      _drawingGift = true;
      _snackTray = false;
      _inviteTray = false;
    });
    try {
      final draft = await openTaskDraft(
        AppServices.of(context).draftStore,
        document: GiftBook.sketchFor(_friend.id),
        page: coloringPageSize,
      );
      try {
        if (!mounted) return;
        final ink = await Navigator.of(context).push<Uint8List>(
          bogleRoute(
            CreateStudioScreen(
              repository: widget.repository,
              draft: draft,
              task: SketchTask(
                title: '${wish.thing} 그려 주기',
                doneLabel: '선물하기',
                emptyMessage: '${_friend.name}에게 줄 그림을 먼저 그려 주세요.',
                onDone: (studio, ink) async => Navigator.pop(studio, ink),
              ),
            ),
          ),
        );
        if (ink == null || !mounted) return;
        await _receive(wish, ink);
        // Given: the next present starts on a clean page.
        await draft.consumeGeneratedDrawing(draft.revision);
      } finally {
        draft.dispose();
      }
    } catch (error) {
      if (mounted) _tell(failureMessage(error, '선물을 전하지 못했어요. 다시 시도해 주세요.'));
    } finally {
      if (mounted) _update(() => _drawingGift = false);
    }
  }

  Future<void> _receive(Wish wish, Uint8List ink) async {
    final png = await trimmedDrawing(ink);
    if (png == null) return;
    await _giftBook.give(
      _friend.id,
      HouseGift(wish: wish, png: png, at: _now(), thanked: true),
    );
    final gifts = await _giftBook.gifts(_friend.id);
    if (!mounted) return;
    _update(() {
      _gifts = gifts;
      _wish = null;
    });
    final status = _status;
    if (status != null && !status.asleep) {
      _care(
        status.copyWith(
          mood: status.mood + 10,
          closeness: status.closeness + 5,
        ),
        TalkTopic.love,
        Reaction.hearts,
        line: thanksIn(_talk.register),
      );
    }
    await _remember('${particle(wish.thing, '을', '를')} 그려서 선물했어요.');
  }

  void _talkOfGift(HouseGift gift) {
    if (_status?.asleep != false || _meal != null) return;
    _update(() {
      // Drawn just now: nothing has happened with it yet.
      _bubble = DateUtils.isSameDay(gift.at, _now())
          ? thanksIn(_talk.register)
          : gift.wish.recallIn(_talk.register);
      _guestSpeaking = false;
      _react(Reaction.hearts);
    });
  }
}
