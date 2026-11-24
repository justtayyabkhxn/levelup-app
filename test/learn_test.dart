import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/kit.dart';
import 'package:pixel_arcade/learn/pick.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/types.dart';
import 'package:pixel_arcade/learn/spell.dart';
import 'package:pixel_arcade/learn/sprint.dart';
import 'package:pixel_arcade/pixel.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi extends Api {
  RunSubmit? run;
  int submits = 0;
  @override
  Future<RunResult> submitRun(RunSubmit r) async {
    run = r;
    submits++;
    return const RunResult(7, 7, 2, true, 1);
  }
}

SprintRound tf(int i, bool v) =>
    SprintRound('$i + 1 = ${v ? i + 1 : i + 2}', v, [Qref('t$i', 'add')], null);
const mcq = QuizRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [Qref('m', 'letters')], 'b is right');
const spell = SpellRound('A pet that purrs', 'cat', [Qref('s', 'pets')], null);

/// The shell for maths Sprint over [rounds] (shuffled per run).
GameInfo sprint(List<Round> rounds) => gameFor('maths', types.first, rounds);

const view = Size(400, 800);
const cs = 400 / 48;

GameCtl newCtl() => GameCtl(faceAt(0));

Future<void> boot(WidgetTester t, Widget game) async {
  t.view.physicalSize = view;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  await Store.init();
  await t.pumpWidget(MaterialApp(home: Scaffold(body: game)));
  await t.pump(const Duration(milliseconds: 100));
}

/// The game loop caps a frame at 0.1s, so advance time in small steps.
Future<void> run(WidgetTester t, double secs) async {
  for (var i = 0; i < secs * 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> settle(WidgetTester t) async {
  await t.pump(const Duration(seconds: 3)); // fires the delayed game-over callback
  await t.pumpWidget(const SizedBox());
}

Future<void> tapCell(WidgetTester t, double x, double y) async {
  await t.tapAt(Offset(x * cs, y * cs));
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('Sprint: RIGHT on a true item scores', (t) async {
    final ctl = newCtl();
    await boot(t, SprintGame(ctl, [tf(1, true), tf(2, true)]));
    await tapCell(t, 12, 94); // RIGHT half
    expect(ctl.correct, 1);
    expect(ctl.over, false);
    await settle(t);
  });

  testWidgets('Sprint: WRONG on a true item ends the run and shows the answer', (t) async {
    final ctl = newCtl();
    await boot(t, SprintGame(ctl, [tf(1, true)]));
    await tapCell(t, 36, 94); // WRONG half
    expect(ctl.over, true);
    expect((ctl.correct, ctl.total), (0, 1));
    await settle(t);
  });

  testWidgets('Pick: correct option scores, 3 misses end it', (t) async {
    final ctl = newCtl();
    await boot(t, PickGame(ctl, List.filled(5, mcq)));
    await tapCell(t, 34.5, 70); // option b
    expect(ctl.correct, 1);
    await run(t, 1); // next question
    for (var i = 0; i < 3; i++) {
      expect(ctl.over, false);
      await tapCell(t, 13.5, 70); // option a: wrong
      await run(t, 1.6);
    }
    expect(ctl.over, true);
    expect((ctl.correct, ctl.total), (1, 4));
    await settle(t);
  });

  testWidgets('Spell: cat scores, tac is a miss', (t) async {
    final ctl = newCtl();
    await boot(t, SpellGame(ctl, [spell, spell]));
    final st = t.state<SpellState>(find.byType(SpellGame));
    Future<void> type(String w) async {
      for (final ch in w.split('')) {
        final i = List.generate(st.tiles.length, (i) => i)
            .firstWhere((i) => !st.used[i] && st.tiles[i] == ch);
        final c = st.tileCenter(i);
        await tapCell(t, c.dx, c.dy);
      }
    }

    await type('tac');
    expect((ctl.correct, ctl.total, st.lives), (0, 1, 2));
    await run(t, 1.6); // explanation, then next word
    await type('cat');
    expect((ctl.correct, ctl.total), (1, 2));
    await settle(t);
  });

  testWidgets('game over submits correct, total and answers with topics', (t) async {
    final api = FakeApi();
    Api.i = api;
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    t.view.physicalSize = view;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: GameShell(sprint([tf(1, true), tf(2, true)]))));
    await t.tap(find.text('TAP TO START'));
    await run(t, .5);
    final r = t.getRect(find.byType(PixelStage));
    await t.tapAt(r.bottomLeft + const Offset(30, -20)); // RIGHT
    await run(t, 1);
    await t.tapAt(r.bottomRight + const Offset(-30, -20)); // WRONG on a true item
    await run(t, 3);
    final sub = api.run!;
    expect((sub.game, sub.correct, sub.total, sub.score), ('maths:sprint', 1, 2, 1));
    expect(sub.answers.map((a) => (a['topic'], a['ok'])), [('add', true), ('add', false)]);
    expect(sub.answers.map((a) => a['q']).toSet(), {'t1', 't2'}); // rounds are shuffled per run
    expect(Store.coins.value, 7); // the server's coinsEarned
    await t.pump(const Duration(seconds: 2));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('no NEW BEST under a higher legacy best, even when the server says newBest',
      (t) async {
    Api.i = FakeApi(); // answers newBest: true
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.profile = Profile(
        id: 's', name: 'Ana', grade: 4, coins: 0, face: 0, emailVerified: false,
        faces: const [0], streak: 0, bests: const {'sums': 12}); // phase 1 Sums best
    t.view.physicalSize = view;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: GameShell(sprint([tf(1, true), tf(2, true)]))));
    await t.tap(find.text('TAP TO START'));
    await run(t, .5);
    final r = t.getRect(find.byType(PixelStage));
    await t.tapAt(r.bottomLeft + const Offset(30, -20)); // RIGHT: score 1
    await run(t, 1);
    await t.tapAt(r.bottomRight + const Offset(-30, -20)); // WRONG: run ends
    await run(t, 3);
    expect(find.text('GAME OVER'), findsOneWidget);
    expect(find.text('NEW BEST!'), findsNothing);
    expect(find.text('BEST 12'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('leaving during the end delay still submits exactly once', (t) async {
    final api = FakeApi();
    Api.i = api;
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    t.view.physicalSize = view;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: GameShell(sprint([tf(1, true), tf(2, true)]))));
    await t.tap(find.text('TAP TO START'));
    await run(t, .5);
    final r = t.getRect(find.byType(PixelStage));
    await t.tapAt(r.bottomRight + const Offset(-30, -20)); // WRONG on a true item: run ends
    await t.pump(const Duration(milliseconds: 100)); // still inside the 1.4s end delay
    expect(api.submits, 1);
    await t.pumpWidget(const SizedBox()); // kid leaves the screen
    await t.pump(const Duration(seconds: 3));
    expect(api.submits, 1);
  });
}
