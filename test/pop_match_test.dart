import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/learn/match.dart';
import 'package:pixel_arcade/learn/pop.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/types.dart';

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

  test('Pop and Match are playable; a list of the wrong round type fails when the game opens', () {
    const sort = SortRound(('A', 'B'), [('x', 0)], [], null);
    for (final id in ['sprint', 'quiz', 'pop', 'match', 'spell']) {
      final b = types.firstWhere((x) => x.id == id).build;
      expect(b, isNotNull, reason: id);
      expect(() => b!(newCtl(), [sort]), throwsA(isA<TypeError>()), reason: id);
    }
  });
}
