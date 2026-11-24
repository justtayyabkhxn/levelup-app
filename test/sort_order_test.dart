import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/order.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/sort.dart';

import 'learn_test.dart' show boot, newCtl, run, settle, tapCell;

const sort = SortRound(
  ('EVEN', 'ODD'),
  [('2', 0), ('3', 1), ('4', 0), ('5', 1), ('6', 0), ('7', 1)],
  [Qref('s1', 'numbers')],
  null,
);
const order = OrderRound('Smallest first', ['3', '1', '2'], ['1', '2', '3'], [Qref('o1', 'ordering')], null);

void main() {
  test('Sort: time per round falls from 15s to 9s by round 10', () {
    expect([for (final q in [0, 5, 10, 15]) SortState.limitFor(q)], [15, 12, 9, 9]);
  });

  testWidgets('Sort: tapping the right side files the card (scored with the round)', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    await tapCell(t, 10, 40); // left: EVEN, card '2'
    expect((ctl.correct, ctl.total, ctl.score, ctl.answers.length, st.lives), (0, 0, 0, 1, 3));
    await run(t, .5);
    expect(st.c, 1);
    expect(st.inBucket, [1, 0]);
    await settle(t);
  });

  testWidgets('Sort: a swipe sends the card that way', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    await run(t, .5);
    await t.dragFrom(const Offset(200, 330), const Offset(-120, 0)); // swipe left: EVEN
    await t.pump(const Duration(milliseconds: 50));
    expect((ctl.answers.single['ok'], ctl.total), (true, 0));
    await settle(t);
  });

  testWidgets('Sort: a swipe right sends the card right', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    await t.dragFrom(const Offset(200, 330), const Offset(120, 0)); // swipe right: ODD, '2' is even
    await t.pump(const Duration(milliseconds: 50));
    expect((ctl.correct, ctl.total, st.lives), (0, 1, 2));
    await settle(t);
  });

  testWidgets('Sort: the third wrong side ends the run', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    for (final (_, b) in sort.cards.take(3)) {
      await tapCell(t, b == 0 ? 38 : 10, 40); // the other side
      await run(t, 1.2); // bounce, then filed
    }
    expect((st.lives, ctl.over), (0, true));
    await settle(t);
  });

  testWidgets('Sort: a right card in flight at time-up is filed, not frozen', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, 14.8);
    await tapCell(t, 10, 40); // '2' to EVEN; the 0.3s flight outlasts the 15s limit
    expect(st.side, 0);
    await run(t, .4);
    expect((st.side, st.c, ctl.correct, st.lives), (null, 1, 0, 2));
    expect(st.inBucket, [1, 0]);
    await settle(t);
  });

  testWidgets('Sort: the wrong side bounces back, costs a heart, then files the card correctly', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    await tapCell(t, 38, 40); // right: ODD, but '2' is even
    expect((ctl.correct, ctl.total, ctl.score, st.lives), (0, 1, 0, 2));
    await run(t, 1.2);
    expect(st.c, 1);
    expect(st.inBucket, [1, 0]);
    await settle(t);
  });

  testWidgets('Sort: sorting all 6 cards moves to the next round', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, .5);
    for (final (_, b) in sort.cards) {
      await tapCell(t, b == 0 ? 10 : 38, 40);
      await run(t, .5);
    }
    expect((ctl.correct, ctl.score), (1, 1));
    await run(t, 1);
    expect((st.q, st.c), (1, 0));
    await settle(t);
  });

  testWidgets('Sort: running out of time costs a heart', (t) async {
    final ctl = newCtl();
    await boot(t, SortGame(ctl, [sort, sort]));
    final st = t.state<SortState>(find.byType(SortGame));
    await run(t, 15.2);
    expect((ctl.total, st.lives), (1, 2));
    await run(t, 1.6);
    expect(st.q, 1);
    await settle(t);
  });

  Future<OrderState> tapOrder(WidgetTester t, List<String> words) async {
    final st = t.state<OrderState>(find.byType(OrderGame));
    for (final w in words) {
      final i = List.generate(st.items.length, (i) => i).firstWhere((i) => !st.used[i] && st.items[i] == w);
      final c = st.tileCenter(i);
      await tapCell(t, c.dx, c.dy);
    }
    return st;
  }

  testWidgets('Order: the right order is one right answer', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, [order, order]));
    final st = await tapOrder(t, ['1', '2', '3']);
    expect((ctl.correct, ctl.total, ctl.score, st.lives), (1, 1, 1, 3));
    await run(t, 1);
    expect(st.q, 1);
    await settle(t);
  });

  testWidgets('Order: tapping a placed tile takes it back', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, [order]));
    final st = await tapOrder(t, ['2']);
    expect(st.slots.first, isNotNull);
    final s = st.slotCenter(0);
    await tapCell(t, s.dx, s.dy);
    expect((st.slots.first, st.used.contains(true)), (null, false));
    await tapOrder(t, ['1', '2', '3']);
    expect(ctl.correct, 1);
    await settle(t);
  });

  testWidgets('Order: a wrong order costs a heart and shows the answer for 1.4s', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, [order, order]));
    final st = await tapOrder(t, ['3', '2', '1']);
    expect((ctl.correct, ctl.total, ctl.score, st.lives), (0, 1, 0, 2));
    expect([for (var i = 0; i < 3; i++) st.slotText(i)], ['1', '2', '3']);
    await run(t, 1.2);
    expect(st.q, 0);
    await run(t, .4);
    expect(st.q, 1);
    await settle(t);
  });

  testWidgets('Order: 20 seconds per round', (t) async {
    final ctl = newCtl();
    await boot(t, OrderGame(ctl, [order, order]));
    final st = t.state<OrderState>(find.byType(OrderGame));
    await run(t, 19.5);
    expect(st.lives, 3);
    await run(t, .7);
    expect((ctl.total, st.lives), (1, 2));
    expect([for (var i = 0; i < 3; i++) st.slotText(i)], ['1', '2', '3']); // the answer shows
    await settle(t);
  });
}
