import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/dash.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/types.dart';

void main() {
  test('dash lanes: the answer and two wrong ones', () {
    const r = QuizRound('p', ['a', 'b', 'c', 'd'], 'c', [], null);
    for (var s = 0; s < 20; s++) {
      final l = dashLanes(r, Random(s));
      expect(l, hasLength(3));
      expect(l, contains('c'));
      expect(l.toSet(), hasLength(3));
    }
  });
  test('dash speeds up from 7s to 3.5s', () {
    expect([DashState.limitFor(0), DashState.limitFor(15), DashState.limitFor(19)], [7, 3.5, 3.5]);
  });
  test('dash rounds parse and the type is listed', () {
    final r = Round.fromJson('dash', {'prompt': 'p', 'options': ['a', 'b', 'c', 'd'], 'answer': 'a', 'qs': []});
    expect(r, isA<QuizRound>());
    expect(types.map((t) => t.id), contains('dash'));
  });
}
