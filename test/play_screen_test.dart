import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/kit.dart';
import 'package:pixel_arcade/learn/play_screen.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi extends Api {
  final catalogs = <String>[]; // subject:topic
  final roundCalls = <String>[];
  Object? roundsError;
  RunSubmit? run;

  @override
  Future<Catalog> catalog(String subject, {String topic = 'all'}) async {
    catalogs.add('$subject:$topic');
    return Catalog(
      subject == 'science' ? const [CatalogTopic('plants', 'Plants', 12)] : const [],
      // quiz unavailable, spell and match missing entirely, sort available but no engine yet
      {'sprint': true, 'quiz': false, 'pop': true, 'sort': true},
    );
  }

  @override
  Future<List<Round>> rounds(String subject, String topic, String type) async {
    roundCalls.add('$subject:$topic:$type');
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

  testWidgets('unavailable and coming-soon types cannot be tapped', (t) async {
    final api = await boot(t, prefs: {'lastSubject': 'science'});
    // quiz (false) + spell and match (missing)
    expect(find.text('Not enough questions yet'), findsNWidgets(3));
    expect(find.text('Coming soon'), findsNWidgets(2)); // sort (available, no engine yet), order
    await t.tap(find.text('QUIZ'));
    await t.tap(find.text('SPELL'));
    await t.tap(find.text('MATCH'));
    await t.tap(find.text('SORT'));
    await t.pumpAndSettle();
    expect(api.roundCalls, isEmpty);
    expect(find.byType(GameShell), findsNothing);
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
