import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/match.dart';
import 'package:pixel_arcade/learn/pop.dart';
import 'package:pixel_arcade/learn/rounds.dart';

import 'learn_test.dart' show boot, newCtl, run, settle, tapCell;

const pop = PopRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [Qref('p', 'letters')], null);
const match = MatchRound(
  [('1+1', '2'), ('2+2', '4'), ('3+3', '6'), ('4+4', '8')],
  [Qref('m1', 'add'), Qref('m2', 'add'), Qref('m3', 'add'), Qref('m4', 'add')],
  null,
);

void main() {
  test('Pop: time per round falls from 8s to 5s by round 10', () {
    expect(
      [
        for (final q in [0, 5, 10, 15]) PopState.limitFor(q),
      ],
      [8, 6.5, 5, 5],
    );
  });

  testWidgets('Pop: tapping the correct bubble scores', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [pop, pop]));
    final st = t.state<PopState>(find.byType(PopGame));
    await run(t, 2); // let the bubbles rise into view
    final c = st.bubbleCenter(st.rightIdx);
    await tapCell(t, c.dx, c.dy);
    expect((ctl.correct, ctl.total, ctl.score, st.lives), (1, 1, 1, 3));
    await settle(t);
  });

  testWidgets('Pop: a wrong tap costs a heart', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [pop, pop]));
    final st = t.state<PopState>(find.byType(PopGame));
    await run(t, 2);
    final c = st.bubbleCenter((st.rightIdx + 1) % 4);
    await tapCell(t, c.dx, c.dy);
    expect((ctl.correct, ctl.total, st.lives), (0, 1, 2));
    await settle(t);
  });

  testWidgets('Pop: letting the right bubble escape costs a heart', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [pop, pop]));
    final st = t.state<PopState>(find.byType(PopGame));
    await run(t, 7.5);
    expect(st.lives, 3); // still rising
    await run(t, 1);
    expect((ctl.correct, ctl.total, st.lives), (0, 1, 2));
    await run(t, 1.6);
    expect(st.q, 1); // next round
    await settle(t);
  });

  testWidgets('Pop: an escape is a miss even when no option matches the answer', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [const PopRound('Pick z', ['a', 'b', 'c', 'd'], 'z', [Qref('p', 'x')], null)]));
    final st = t.state<PopState>(find.byType(PopGame));
    expect(st.rightIdx, -1);
    await run(t, 8.5);
    expect((ctl.correct, ctl.total, st.lives), (0, 1, 2));
    await settle(t);
  });

  testWidgets('Pop: neighbouring bubbles never overlap, wherever they wobble', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, [pop]));
    final st = t.state<PopState>(find.byType(PopGame));
    for (final w in [-5.0, 5.0]) {
      for (var i = 0; i < 4; i++) {
        st.wobble[i].x = i.isEven ? w : -w; // neighbours swing toward each other
      }
      for (var i = 0; i < 3; i++) {
        final gap = st.bubbleCenter(i + 1).dx - st.bubbleCenter(i).dx;
        expect(gap, greaterThan(PopState.bw + 1), reason: 'hit boxes $i/${i + 1}');
      }
      expect(st.bubbleCenter(0).dx - PopState.bw / 2, greaterThanOrEqualTo(0));
      expect(st.bubbleCenter(3).dx + PopState.bw / 2, lessThanOrEqualTo(PopState.cols));
    }
    await settle(t);
  });

  testWidgets('Pop: the third miss ends the run', (t) async {
    final ctl = newCtl();
    await boot(t, PopGame(ctl, List.filled(5, pop)));
    final st = t.state<PopState>(find.byType(PopGame));
    for (var k = 0; k < 3; k++) {
      await run(t, 2); // bubbles rise into view
      final c = st.bubbleCenter((st.rightIdx + 1) % 4);
      await tapCell(t, c.dx, c.dy);
      expect(st.lives, 2 - k);
      if (k < 2) await run(t, 1.5); // the miss hold, then the next round
    }
    expect(ctl.over, isTrue);
    await settle(t);
  });

  testWidgets('Match: taps are ignored while a miss wobbles; the third miss ends the run',
      (t) async {
    final ctl = newCtl();
    await boot(t, MatchGame(ctl, [match, match]));
    final st = t.state<MatchState>(find.byType(MatchGame));
    Future<void> pair(int left, int right) async {
      final l = st.leftCenter(left), r = st.rightCenter(st.slotOf(right));
      await tapCell(t, l.dx, l.dy);
      await tapCell(t, r.dx, r.dy);
    }

    await pair(0, 1); // wrong
    await pair(2, 2); // right, but inside the wobble: ignored
    expect(st.locked, [false, false, false, false]);
    expect((ctl.total, st.lives), (1, 2));
    await run(t, .6);
    await pair(0, 2);
    await run(t, .6);
    expect((ctl.over, st.lives), (false, 1));
    await pair(1, 3);
    expect((ctl.over, st.lives), (true, 0));
    await settle(t);
  });

  testWidgets('Match: correct pair locks, wrong pair is a miss, 4 pairs advance', (t) async {
    final ctl = newCtl();
    await boot(t, MatchGame(ctl, [match, match, match]));
    final st = t.state<MatchState>(find.byType(MatchGame));
    Future<void> pair(int left, int right) async {
      final l = st.leftCenter(left), r = st.rightCenter(st.slotOf(right));
      await tapCell(t, l.dx, l.dy);
      await tapCell(t, r.dx, r.dy);
    }

    await pair(0, 0);
    expect(st.locked, [true, false, false, false]);
    expect((ctl.score, ctl.correct, st.lives), (1, 1, 3));

    await pair(1, 2); // wrong
    expect(st.locked, [true, false, false, false]);
    expect((ctl.correct, ctl.total, st.lives), (1, 2, 2));
    await run(t, .6); // wobble

    for (final i in [1, 2, 3]) {
      await pair(i, i);
    }
    expect(ctl.score, 4); // a miss: no bonus
    await run(t, 1);
    expect(st.q, 1);
    expect(st.locked, [false, false, false, false]);

    for (final i in [0, 1, 2, 3]) {
      await pair(i, i);
    }
    expect(ctl.score, 4 + 4 + 2); // no-miss round bonus
    expect(ctl.answers.where((a) => a['ok'] == true).map((a) => a['q']).take(4), ['m1', 'm2', 'm3', 'm4']);
    await settle(t);
  });

  testWidgets('Match: a run is at most 10 rounds', (t) async {
    final ctl = newCtl();
    await boot(t, MatchGame(ctl, List.filled(12, match)));
    expect(t.state<MatchState>(find.byType(MatchGame)).n, 10);
    await settle(t);
  });
}
