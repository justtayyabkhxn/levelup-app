// More time for hard or long questions: limit = base x factor(difficulty) + reading(prompt).
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/order.dart';
import 'package:pixel_arcade/learn/pick.dart';
import 'package:pixel_arcade/learn/pop.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/sort.dart';
import 'package:pixel_arcade/learn/spell.dart';
import 'package:pixel_arcade/learn/sprint.dart';

import 'learn_test.dart' show boot, newCtl, run, settle, tapCell;

/// A prompt of [n] characters.
String text(int n) => 'x' * n;

void main() {
  test('difficulty parses on every type; missing or junk is 1', () {
    const qs = [
      {'q': 'q', 'topic': 't'}
    ];
    final rounds = {
      'sprint': {'prompt': 'p', 'truth': true},
      'quiz': {'prompt': 'p', 'options': ['a', 'b'], 'answer': 'a'},
      'pop': {'prompt': 'p', 'options': ['a', 'b'], 'answer': 'a'},
      'match': {'pairs': [{'left': 'l', 'right': 'r'}]},
      'sort': {'buckets': ['A', 'B'], 'cards': [{'text': 'x', 'bucket': 1}]},
      'order': {'prompt': 'p', 'items': ['b', 'a'], 'answer': ['a', 'b']},
      'spell': {'clue': 'c', 'answer': 'cat'},
    };
    for (final MapEntry(key: type, value: j) in rounds.entries) {
      expect(Round.fromJson(type, {...j, 'qs': qs, 'difficulty': 3}).difficulty, 3, reason: type);
      expect(Round.fromJson(type, {...j, 'qs': qs}).difficulty, 1, reason: type);
      expect(Round.fromJson(type, {...j, 'qs': qs, 'difficulty': 'hard'}).difficulty, 1, reason: type);
    }
  });

  test('limit = base x factor(difficulty) + reading(prompt)', () {
    const easy = SpellRound('c', 'cat', [], null);
    const mid = SpellRound('c', 'cat', [], null, difficulty: 2);
    const hard = SpellRound('c', 'cat', [], null, difficulty: 3);
    expect(timeLimit(10, easy), 10);
    expect(timeLimit(10, mid), 12.5);
    expect(timeLimit(10, hard), 15);
    // +1s per full 40 characters beyond the first 60, capped at +4s
    expect([for (final n in [60, 99, 100, 139, 140, 220, 400]) timeLimit(10, easy, text(n))],
        [10, 10, 11, 11, 12, 14, 14]);
    expect(timeLimit(10, hard, text(300)), 15 + 4);
  });

  testWidgets('Order: 20s x factor, no reading time', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, [OrderRound(text(300), const ['b', 'a'], const ['a', 'b'], const [], null, difficulty: 3)]));
    expect(t.state<OrderState>(find.byType(OrderGame)).limit, 30);
    await settle(t);
  });

  testWidgets('Spell: 20s x factor + reading of the clue', (t) async {
    final ctl = newCtl();
    await boot(t, SpellGame(ctl, [SpellRound(text(100), 'cat', const [], null, difficulty: 2)]));
    expect(t.state<SpellState>(find.byType(SpellGame)).limit, 26);
    await settle(t);
  });

  testWidgets('Pop: the scaled limit drives the bubble rise', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [PopRound(text(140), const ['a', 'b', 'c', 'd'], 'b', const [], null, difficulty: 3)]));
    final st = t.state<PopState>(find.byType(PopGame));
    expect(st.limit, 8 * 1.5 + 2);
    await run(t, 13.5);
    expect((ctl.total, st.gone(st.rightIdx)), (0, false));
    await run(t, 1);
    expect(ctl.total, 1);
    await settle(t);
  });

  testWidgets('Sort: reading time from the longest card, fixed for the whole round', (t) async {
    final ctl = newCtl();
    final cards = [('a', 0), ('b', 1), (text(100), 0), ('c', 1)];
    await boot(t, SortGame(ctl, [SortRound(const ('A', 'B'), cards, const [], null, difficulty: 2)]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    for (final (_, b) in cards) {
      expect(st.limit, 15 * 1.25 + 1);
      await tapCell(t, b == 0 ? 10 : 38, 40);
      await run(t, .5);
    }
    expect((st.c, st.limit), (4, 15 * 1.25 + 1));
    await settle(t);
  });

  testWidgets('Quiz: a difficulty-3 round gets 15s instead of 10s', (t) async {
    final ctl = newCtl();
    await boot(t, PickGame(ctl, const [QuizRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [], null, difficulty: 3)]));
    await run(t, 14.5);
    expect(ctl.total, 0);
    await run(t, 1);
    expect(ctl.total, 1);
    await settle(t);
  });

  testWidgets('Sprint: a difficulty-3 round gets 9s instead of 6s', (t) async {
    final ctl = newCtl();
    await boot(t, SprintGame(ctl, const [SprintRound('1 + 1 = 2', true, [Qref('t', 'add')], null, difficulty: 3)]));
    await run(t, 8.5);
    expect(ctl.over, false);
    await run(t, 1.5);
    expect(ctl.over, true);
    await settle(t);
  });
}
