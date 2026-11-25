import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/kit.dart';
import 'package:pixel_arcade/learn/play_screen.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/types.dart';
import 'package:pixel_arcade/pixel.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi extends Api {
  final catalogs = <String>[]; // subject:topic
  final roundCalls = <String>[];
  Object? roundsError, catalogError;
  Completer<void>? roundsGate; // holds rounds() open while set
  RunSubmit? run;

  @override
  Future<Catalog> catalog(String subject, {String topic = 'all'}) async {
    catalogs.add('$subject:$topic');
    if (catalogError != null) throw catalogError!;
    return Catalog(
      subject == 'science'
          ? const [CatalogTopic('plants', 'Plants', 12)]
          : subject == 'maths'
              ? const [CatalogTopic('fractions', 'Fractions', 999)] // generated: the server's sentinel count
              : const [],
      // quiz unavailable; match, order and spell missing entirely
      {'sprint': true, 'quiz': false, 'pop': true, 'sort': true},
    );
  }

  @override
  Future<List<Round>> rounds(String subject, String topic, String type) async {
    roundCalls.add('$subject:$topic:$type');
    await roundsGate?.future;
    if (roundsError == 'empty') return [];
    if (roundsError != null) throw roundsError!;
    return [
      for (var i = 0; i < 3; i++) SprintRound('Plants need light $i', true, [Qref('q$i', 'plants')], null),
    ];
  }

  @override
  Future<RunResult> submitRun(RunSubmit r) async {
    run = r;
    return const RunResult(3, 3, 1, true, 1);
  }
}

Future<FakeApi> boot(WidgetTester t,
    {Map<String, Object> prefs = const {}, Widget home = const PlayScreen()}) async {
  t.view.physicalSize = const Size(400, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  await Store.init();
  final api = FakeApi();
  Api.i = api;
  await t.pumpWidget(MaterialApp(home: home));
  await t.pump();
  return api;
}

/// The game loop caps a frame at 0.1s, so advance time in small steps.
Future<void> run(WidgetTester t, double secs) async {
  for (var i = 0; i < secs * 20; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('choosing Science loads its topic list', (t) async {
    final api = await boot(t);
    expect(api.catalogs, ['maths:all']);
    await t.tap(find.byKey(const Key('subject')));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('SCIENCE')));
    await t.pumpAndSettle();
    expect(api.catalogs.last, 'science:all');
    expect(Store.lastSubject, 'science');
    await t.tap(find.byKey(const Key('topic')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Plants (12)')),
        findsOneWidget);
    await t.tap(find.text('Plants (12)'));
    await t.pumpAndSettle();
    expect(api.catalogs.last, 'science:plants'); // availability depends on the topic
    expect(Store.lastTopic, 'plants');
  });

  testWidgets('a generated Maths topic shows no question count', (t) async {
    await boot(t);
    await t.tap(find.byKey(const Key('topic')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Fractions')), findsOneWidget);
    expect(find.textContaining('999'), findsNothing);
  });

  testWidgets('unavailable types cannot be tapped', (t) async {
    final api = await boot(t, prefs: {'lastSubject': 'science'});
    // quiz (false) + dash, match, order and spell (missing)
    expect(find.text('Not enough questions yet'), findsNWidgets(5));
    expect(find.text('NEW'), findsNWidgets(3)); // sprint, pop, sort
    await t.tap(find.text('QUIZ'));
    await t.tap(find.text('SPELL'));
    await t.tap(find.text('MATCH'));
    await t.tap(find.text('ORDER'));
    await t.pumpAndSettle();
    expect(api.roundCalls, isEmpty);
    expect(find.byType(GameShell), findsNothing);
  });

  test('every type has an engine that takes its own rounds and rejects any other kind', () {
    const own = <String, Round>{
      'sprint': SprintRound('1 + 1 = 2', true, [], null),
      'quiz': QuizRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [], null),
      'pop': PopRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [], null),
      'dash': QuizRound('Pick b', ['a', 'b', 'c', 'd'], 'b', [], null),
      'match': MatchRound([('1+1', '2')], [], null),
      'sort': SortRound(('A', 'B'), [('x', 0)], [], null),
      'order': OrderRound('Order', ['b', 'a', 'c'], ['a', 'b', 'c'], [], null),
      'spell': SpellRound('A pet', 'cat', [], null),
    };
    expect(types.map((t) => t.id), own.keys);
    for (final t in types) {
      final (a, b) = (GameCtl(faceAt(0)), GameCtl(faceAt(0)));
      expect(t.build(a, [own[t.id]!]), isA<GameWidget>(), reason: t.id);
      final other = t.id == 'spell' ? own['sort']! : own['spell']!;
      expect(() => t.build(b, [other]), throwsA(isA<TypeError>()), reason: t.id);
      a.dispose();
      b.dispose();
    }
  });

  testWidgets('a thin, empty or offline topic shows a message and stays on the Play screen', (t) async {
    final api = await boot(t, prefs: {'lastSubject': 'science'});
    for (final (err, copy) in [
      (const ApiError(404, 'not_enough'), 'Not enough questions yet for this topic. Try another one.'),
      ('empty', 'Not enough questions yet for this topic. Try another one.'),
      (const ApiError(0, 'offline'), 'Connect to the internet once to download questions'),
    ]) {
      api.roundsError = err;
      await t.tap(find.text('SPRINT'));
      await t.pumpAndSettle();
      expect(find.byType(GameShell), findsNothing);
      expect(find.text(copy), findsOneWidget);
    }
    expect(api.roundCalls, List.filled(3, 'science:all:sprint'));
    expect(Store.lastType, isNull); // no game opened: nothing remembered
  });

  testWidgets('tiles keep their look while a game loads, and a second tap is ignored', (t) async {
    final api = await boot(t, prefs: {'lastSubject': 'science'});
    api.roundsGate = Completer();
    await t.tap(find.text('SPRINT'));
    await t.pump();
    expect(t.widget<PlayTile>(find.byKey(const Key('type-pop'))).onTap, isNotNull); // not greyed
    await t.tap(find.text('POP'));
    await t.pump();
    expect(api.roundCalls, ['science:all:sprint']);
    api.roundsGate!.complete();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(GameShell), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a catalog that fails with no cache offers RETRY', (t) async {
    final api = await boot(t);
    api.catalogError = const ApiError(0, 'offline');
    await t.tap(find.byKey(const Key('subject')));
    await t.pumpAndSettle();
    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('GK')));
    await t.pumpAndSettle();
    expect(find.text('Connect to the internet once to download questions'), findsOneWidget);
    api.catalogError = null;
    await t.tap(find.text('RETRY'));
    await t.pump();
    expect(api.catalogs, ['maths:all', 'gk:all', 'gk:all']);
    expect(find.text('RETRY'), findsNothing);
    expect(find.text('NEW'), findsNWidgets(3)); // tiles loaded
  });

  testWidgets('Sprint plays SprintRounds and posts science:sprint', (t) async {
    final api = await boot(t, prefs: {'lastSubject': 'science'});
    await t.tap(find.text('SPRINT'));
    await t.pump();
    await t.pump(const Duration(seconds: 1)); // route wipe
    expect(find.byType(GameShell), findsOneWidget);
    expect(Store.lastType, 'sprint');
    await t.tap(find.text('TAP TO START'));
    await run(t, .5);
    final r = t.getRect(find.byType(PixelStage));
    await t.tapAt(r.bottomLeft + const Offset(30, -20)); // RIGHT on a true round
    await run(t, 1);
    await t.tapAt(r.bottomRight + const Offset(-30, -20)); // WRONG: run ends
    await run(t, 3);
    final sub = api.run!;
    expect((sub.game, sub.correct, sub.total), ('science:sprint', 1, 2));
    expect(sub.answers.every((a) => a['topic'] == 'plants'), true);
    expect(Store.best('science:sprint'), sub.score);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a Home subject tile preselects its subject over the last pick', (t) async {
    final api = await boot(t,
        prefs: {'lastSubject': 'science', 'lastTopic': 'plants'}, home: const PlayScreen(subject: 'gk'));
    expect(api.catalogs, ['gk:all']);
  });
}
