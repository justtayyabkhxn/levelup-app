import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/kit.dart';
import 'package:pixel_arcade/leaderboard.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/learn/types.dart';
import 'package:pixel_arcade/main.dart';
import 'package:pixel_arcade/pixel.dart';
import 'package:pixel_arcade/save_progress.dart';
import 'package:pixel_arcade/sound.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Profile prof({bool verified = true}) => Profile(
    id: 's', name: 'Aarav', grade: 5, coins: 10, face: 0, emailVerified: verified,
    faces: const [0], streak: 0, bests: const {});

/// This week's end, the same for every board in a test run.
final weekEnd = DateTime.now().add(const Duration(days: 2, hours: 3));

Map boardJson({int? me, int n = 3, int mePoints = 0, String period = 'week', DateTime? ends}) => {
      'period': period,
      'key': '2026-W48',
      'endsAt': (ends ?? weekEnd).toUtc().toIso8601String(),
      'rows': [
        for (var i = 0; i < n; i++)
          {'rank': i + 1, 'name': 'Kid${i + 1}', 'face': i, 'grade': 5, 'points': 100 - i}
      ],
      'me': {'rank': me, 'points': mePoints, 'verified': me != null},
    };

class FakeApi extends Api {
  final Profile p;
  final List<Map> boards; // successive leaderboard responses; the last one repeats
  final calls = <String>[];
  Object? fail;
  final int won;
  FakeApi(this.p, {this.boards = const [], this.fail, this.won = 0});

  @override
  Future<Board> leaderboard(String period, {bool live = false, bool fresh = false}) async {
    calls.add('lb:$period${fresh ? ':fresh' : live ? ':live' : ''}');
    if (fail != null) throw fail!;
    return Board.fromJson(boards.length > 1 ? boards.removeAt(0) : boards.first);
  }

  @override
  Future<({int won, int? rank})> claimRewards() async {
    calls.add('rewards');
    if (fail != null) throw fail!;
    Store.setCoins(Store.coins.value + won);
    return (won: won, rank: won > 0 ? 2 : null);
  }

  @override
  Future<Profile> me() async {
    calls.add('me');
    return Store.profile = p;
  }

  @override
  Future<void> flushQueue() async => calls.add('flush');

  @override
  Future<RunResult> submitRun(RunSubmit r) async {
    calls.add('run');
    return const RunResult(3, 13, 2, true, 1);
  }
}

class FakeAudio implements AudioBackend {
  final log = <String>[];
  @override
  Future<void> init() async {}
  @override
  void playSfx(String name, double vol, double pitch) {}
  @override
  void startMusic(String track, double vol) => log.add(track);
  @override
  void stopMusic({required bool fade}) {}
  @override
  void setMusicVolume(double v) {}
  @override
  void pause(bool p) {}
}

Future<void> boot(WidgetTester t, Widget home, {Profile? p}) async {
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  await Store.init();
  Store.profile = p;
  await t.pumpWidget(const SizedBox()); // fresh state on every boot
  await t.pumpWidget(MaterialApp(home: home));
  await t.pump(const Duration(seconds: 1));
}

Color? bg(WidgetTester t, Finder f) => t.widget<Container>(f).color;

SprintRound tf(int i) => SprintRound('$i + 1 = ${i + 1}', true, [Qref('t$i', 'add')], null);

void main() {
  testWidgets('unverified child sees the board and a banner to SaveProgress', (t) async {
    final api = FakeApi(prof(verified: false), boards: [boardJson()]);
    await boot(t, LeaderboardPage(api: api), p: prof(verified: false));
    expect(find.text('Kid1'), findsOneWidget);
    const banner = 'Ask a grown-up to save your progress to join the leaderboard';
    expect(find.text(banner), findsOneWidget);
    await t.tap(find.text(banner));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(SaveProgress), findsOneWidget);
  });

  testWidgets('my row is highlighted, top 3 get crowns, results music plays', (t) async {
    final audio = FakeAudio();
    Sfx.useBackend(audio);
    final api = FakeApi(prof(), boards: [boardJson(me: 2, n: 5)]);
    await boot(t, LeaderboardPage(api: api), p: prof());
    expect(audio.log, contains('results'));
    expect(find.text(
        'Ask a grown-up to save your progress to join the leaderboard'), findsNothing);
    final me = find.byKey(const ValueKey('me'));
    expect(find.descendant(of: me, matching: find.text('Kid2')), findsOneWidget);
    expect(bg(t, me), C.blue);
    expect(find.byKey(const ValueKey('crown')), findsNWidgets(3));
    expect(find.textContaining('RESETS IN'), findsOneWidget);
    expect(find.textContaining('2D 0'), findsOneWidget); // Doto countdown, days first
    await t.tap(find.text('MONTH'));
    await t.pump();
    expect(api.calls, ['lb:week', 'lb:month']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('my rank outside the top 50 is pinned at the bottom', (t) async {
    final api = FakeApi(prof(), boards: [boardJson(me: 72, mePoints: 9)]);
    await boot(t, LeaderboardPage(api: api), p: prof());
    final me = find.byKey(const ValueKey('me'));
    expect(find.descendant(of: me, matching: find.text('72')), findsOneWidget);
    expect(find.descendant(of: me, matching: find.text('Aarav')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('offline with no cache shows a friendly message', (t) async {
    final api = FakeApi(prof(), boards: [], fail: const ApiError(0, 'offline'));
    await boot(t, LeaderboardPage(api: api), p: prof());
    expect(find.textContaining("You're offline"), findsOneWidget);
    api.fail = null;
    api.boards.add(boardJson());
    await t.tap(find.text('RETRY'));
    await t.pump();
    expect(find.text('Kid1'), findsOneWidget);
    expect(api.calls, ['lb:week', 'lb:week']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the board is fetched again when the countdown reaches zero', (t) async {
    final api = FakeApi(prof(), boards: [
      boardJson(ends: DateTime.now()), // at zero by the first tick
      boardJson(n: 5),
    ]);
    await boot(t, LeaderboardPage(api: api), p: prof()); // pumps 1s: one tick
    await t.pump();
    expect(api.calls, ['lb:week', 'lb:week']);
    expect(find.text('Kid5'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(api.calls.length, 2); // the new board has not ended
    await t.pumpWidget(const SizedBox());
  });

  test('leaderboard falls back to the cached board offline; rewards update coins', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.token = 'tok';
    Store.profile = prof();
    var up = true;
    final api = Api(
        client: MockClient((r) async {
          if (!up) throw http.ClientException('down');
          if (r.url.path.endsWith('/me/rewards')) {
            expect(r.method, 'POST');
            return http.Response(jsonEncode({'won': 30, 'coins': 130, 'rank': 2}), 200);
          }
          expect(r.url.queryParameters['period'], 'week');
          return http.Response(jsonEncode(boardJson(me: 2)), 200);
        }));
    final b = await api.leaderboard('week');
    expect((b.rows.length, b.myRank, b.rows.first.name), (3, 2, 'Kid1'));
    final r = await api.claimRewards();
    expect((r.won, r.rank, Store.coins.value, Store.profile!.coins), (30, 2, 130, 130));
    up = false;
    expect((await api.leaderboard('week')).myRank, 2);
    expect(() => api.leaderboard('month'), throwsA(isA<ApiError>()));
  });

  test('live and fresh boards never come from the cache; only fresh sends fresh=1', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.profile = prof();
    var up = true;
    final urls = <Uri>[];
    final api = Api(client: MockClient((r) async {
      if (!up) throw http.ClientException('down');
      urls.add(r.url);
      return http.Response(jsonEncode(boardJson(me: 2)), 200);
    }));
    await api.leaderboard('week');
    await api.leaderboard('week', live: true);
    await api.leaderboard('week', fresh: true);
    expect(urls.map((u) => u.queryParameters['fresh']), [null, null, '1']);
    up = false;
    expect((await api.leaderboard('week')).myRank, 2); // the page may show the last board
    await expectLater(api.leaderboard('week', live: true), throwsA(isA<ApiError>()));
    await expectLater(api.leaderboard('week', fresh: true), throwsA(isA<ApiError>()));
  });

  Future<void> playRun(WidgetTester t, FakeApi api) async {
    Api.i = api;
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.profile = api.p;
    await t.pumpWidget(MaterialApp(home: GameShell(gameFor('maths', types.first, [tf(1), tf(2)]))));
    await t.tap(find.text('TAP TO START'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    final r = t.getRect(find.byType(PixelStage));
    await t.tapAt(r.bottomRight + const Offset(-30, -20)); // WRONG on a true item: run ends
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('the climbed message appears when my week rank improves', (t) async {
    final api = FakeApi(prof(), boards: [boardJson(me: 5), boardJson(me: 2)]);
    await playRun(t, api);
    // baseline: live (never a stale offline board); after the run: fresh=1
    expect(api.calls, ['lb:week:live', 'run', 'lb:week:fresh']);
    expect(find.text('You climbed 3 places!'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('no climbed message across the weekly rollover', (t) async {
    final api = FakeApi(prof(), boards: [
      boardJson(me: 5, ends: DateTime.now()), // last week's board
      boardJson(me: 2, ends: DateTime.now().add(const Duration(days: 7))),
    ]);
    await playRun(t, api);
    expect(api.calls, ['lb:week:live', 'run', 'lb:week:fresh']);
    expect(find.textContaining('You climbed'), findsNothing);
    expect(find.text('AGAIN'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('no climbed message when the rank holds, fails, or the child is unverified',
      (t) async {
    await playRun(t, FakeApi(prof(), boards: [boardJson(me: 2), boardJson(me: 2)]));
    expect(find.textContaining('You climbed'), findsNothing);
    expect(find.text('AGAIN'), findsOneWidget);
    await t.pumpWidget(const SizedBox());

    await playRun(t, FakeApi(prof(), fail: Exception('down')));
    expect(find.text('AGAIN'), findsOneWidget); // results still show
    await t.pumpWidget(const SizedBox());

    final unverified = FakeApi(prof(verified: false), boards: [boardJson()]);
    await playRun(t, unverified);
    expect(unverified.calls, ['run']);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('launch claims weekly rewards for verified children; dialog only on a win',
      (t) async {
    final api = FakeApi(prof(), won: 30);
    await boot(t, Home(api: api), p: prof());
    expect(api.calls.where((c) => c == 'rewards').length, 1);
    expect(find.text('+30'), findsOneWidget);
    expect(Store.coins.value, 40);

    final none = FakeApi(prof());
    await boot(t, Home(api: none), p: prof());
    expect(none.calls, contains('rewards'));
    expect(find.text('WEEKLY REWARD'), findsNothing);

    final kid = FakeApi(prof(verified: false), won: 30);
    await boot(t, Home(api: kid), p: prof(verified: false));
    expect(kid.calls, isNot(contains('rewards')));
  });

  testWidgets('home has a leaderboard button', (t) async {
    final api = FakeApi(prof(), boards: [boardJson()]);
    await boot(t, Home(api: api), p: prof());
    await t.tap(find.byKey(const Key('leaderboard')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LeaderboardPage), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
