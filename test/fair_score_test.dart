// Fair scoring: a capped streak bonus, and Order and Sort scored per round.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/match.dart';
import 'package:pixel_arcade/learn/order.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/sort.dart';

import 'learn_test.dart' show boot, newCtl, run, settle, tapCell;

const sortR = SortRound(
  ('EVEN', 'ODD'),
  [('2', 0), ('3', 1), ('4', 0), ('5', 1), ('6', 0), ('7', 1)],
  [Qref('s1', 'numbers')],
  null,
);
const orderR = OrderRound('Smallest first', ['3', '1', '2'], ['1', '2', '3'], [Qref('o1', 'ordering')], null);
const matchR = MatchRound(
  [('1+1', '2'), ('2+2', '4'), ('3+3', '6'), ('4+4', '8')],
  [Qref('m1', 'add'), Qref('m2', 'add'), Qref('m3', 'add'), Qref('m4', 'add')],
  null,
);

void main() {
  testWidgets('a right answer scores 1 + min(streak / 3, 2): 20 in a row is 53', (t) async {
    await boot(t, const SizedBox()); // sound and storage ready
    final ctl = newCtl();
    final got = <int>[];
    for (var i = 0; i < 20; i++) {
      final before = ctl.score;
      ctl.answer(const [], true);
      got.add(ctl.score - before);
    }
    expect(got.take(9), [1, 1, 2, 2, 2, 3, 3, 3, 3]);
    expect(got.reduce((a, b) => a > b ? a : b), 3); // bonus capped at +2
    expect(ctl.score, 53);
  });

  testWidgets('Order: a right round scores 1 + bonus, not a point per item; perfect game 53', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, List.filled(20, orderR)));
    final st = t.state<OrderState>(find.byType(OrderGame));
    for (var r = 0; r < 20; r++) {
      for (final w in ['1', '2', '3']) {
        final c = st.tileCenter(st.items.indexOf(w));
        await tapCell(t, c.dx, c.dy);
      }
      if (r == 0) expect(ctl.score, 1);
      await run(t, 1);
    }
    expect((ctl.score, ctl.correct, ctl.total, ctl.over), (53, 20, 20, true));
    await settle(t);
  });

  Future<void> sortRound(WidgetTester t, {int wrongAt = -1}) async {
    for (var i = 0; i < sortR.cards.length; i++) {
      final b = sortR.cards[i].$2;
      final side = i == wrongAt ? 1 - b : b;
      await tapCell(t, side == 0 ? 10 : 38, 40);
      await run(t, i == wrongAt ? 1.2 : .5);
    }
    await run(t, 1);
  }

  testWidgets('Sort: cards score nothing alone; a clean round scores 1 + bonus; perfect game 53', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, List.filled(20, sortR)));
    await run(t, .5);
    await tapCell(t, 10, 40); // '2' to EVEN: right, but no points yet
    expect((ctl.score, ctl.correct, ctl.streak), (0, 0, 0));
    expect(ctl.answers.last, {'q': 's1', 'topic': 'numbers', 'ok': true});
    await run(t, .5);
    for (var i = 1; i < sortR.cards.length; i++) {
      await tapCell(t, sortR.cards[i].$2 == 0 ? 10 : 38, 40);
      await run(t, .5);
    }
    expect((ctl.score, ctl.correct, ctl.total, ctl.streak), (1, 1, 1, 1));
    await run(t, 1);
    for (var r = 1; r < 20; r++) {
      await sortRound(t);
    }
    expect((ctl.score, ctl.correct, ctl.total, ctl.over), (53, 20, 20, true));
    await settle(t);
  });

  testWidgets('Sort: one wrong card loses a heart, breaks the streak and the round scores 0', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, List.filled(3, sortR)));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    await sortRound(t); // clean: 1
    await sortRound(t, wrongAt: 3);
    expect((ctl.score, ctl.correct, ctl.total, ctl.streak, st.lives), (1, 1, 2, 0, 2));
    await sortRound(t); // clean again: the streak starts over at 1
    expect((ctl.score, ctl.correct, ctl.streak), (2, 2, 1));
    await settle(t);
  });

  testWidgets('Match: unchanged, a perfect game of 10 rounds is 60', (t) async {
    final ctl = newCtl();
    await boot(t, MatchGame(ctl, List.filled(10, matchR)));
    final st = t.state<MatchState>(find.byType(MatchGame));
    for (var r = 0; r < 10; r++) {
      for (var i = 0; i < 4; i++) {
        final l = st.leftCenter(i), rc = st.rightCenter(st.slotOf(i));
        await tapCell(t, l.dx, l.dy);
        await tapCell(t, rc.dx, rc.dy);
      }
      await run(t, 1);
    }
    expect((ctl.score, ctl.over), (60, true));
    await settle(t);
  });
}
