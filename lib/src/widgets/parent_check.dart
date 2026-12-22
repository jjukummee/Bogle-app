import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/bogle_theme.dart';
import 'bogle_dialog.dart';

/// Asks something a small child can't answer yet, before anything that is a
/// grown-up's to decide (printing). True once it is answered.
Future<bool> askGrownUp(BuildContext context, {math.Random? random}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _ParentCheck(random ?? math.Random()),
    ) ??
    false;

class _ParentCheck extends StatefulWidget {
  const _ParentCheck(this.random);
  final math.Random random;
  @override
  State<_ParentCheck> createState() => _ParentCheckState();
}

class _ParentCheckState extends State<_ParentCheck> {
  late int _a, _b;
  late List<int> _answers;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  void _ask() {
    final random = widget.random;
    _a = 6 + random.nextInt(4);
    _b = 3 + random.nextInt(6);
    final right = _a * _b;
    _answers = [right, right + _a, right - _b, right + 1]..shuffle(random);
  }

  void _answer(int value) {
    if (value == _a * _b) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _wrong = true;
      _ask();
    });
  }

  @override
  Widget build(BuildContext context) => BogleDialog(
    title: '어른과 함께해요',
    subtitle: '출력은 보호자가 도와주세요.',
    width: 460,
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('취소'),
      ),
    ],
    child: Column(
      children: [
        Text(
          '$_a × $_b = ?',
          key: const ValueKey('parent-question'),
          style: const TextStyle(
            fontFamily: bogleDisplayFont,
            fontSize: 40,
            color: BogleColors.text,
          ),
        ),
        SizedBox(
          height: 26,
          child: Text(
            _wrong ? '다시 한번 풀어 주세요.' : '',
            style: const TextStyle(fontSize: 14, color: BogleColors.muted),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final value in _answers)
              SizedBox(
                width: 88,
                height: 60,
                child: OutlinedButton(
                  key: ValueKey('parent-answer-$value'),
                  onPressed: () => _answer(value),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: BogleColors.text,
                    side: const BorderSide(color: BogleColors.blueSoft),
                    padding: EdgeInsets.zero,
                    textStyle: const TextStyle(
                      fontFamily: bogleDisplayFont,
                      fontSize: 24,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text('$value'),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
