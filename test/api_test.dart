import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map student(int grade) => {
      'id': 's1',
      'name': 'Ana',
      'grade': grade,
      'emailVerified': false,
      'coins': 0,
      'face': 0,
      'faces': [0],
      'streak': {'day': '2026-11-23', 'count': 2},
      'bests': {'sums': 5},
    };

Map rounds(String prompt) => {
      'rounds': [
        {'prompt': prompt, 'truth': true, 'qs': [{'q': 'q1', 'topic': 'add'}]}
      ],
    };

String prompt(List<Round> r) => (r.single as SprintRound).prompt;

Api down() => Api(client: MockClient((_) async => throw http.ClientException('down')));

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
  });

  test('createStudent stores token and profile', () async {
    final api = Api(
        client: MockClient((r) async =>
            http.Response(jsonEncode({'token': 'tok', 'student': student(4)}), 201)));
    final p = await api.createStudent('Ana', 4);
    expect(p.streak, 2);
    expect(Store.token, 'tok');
    expect(Store.profile!.name, 'Ana');
  });

  test('rounds hits the endpoint with bearer; offline returns cache', () async {
    Store.token = 'tok';
    Store.profile = Profile.fromJson(student(4));
    Uri? url;
    String? auth;
    final api = Api(client: MockClient((r) async {
      url = r.url;
      auth = r.headers['authorization'];
      return http.Response(jsonEncode(rounds('a')), 200);
    }));
    expect(prompt(await api.rounds('maths', 'all', 'sprint')), 'a');
    expect(url!.path, '/api/v1/rounds');
    expect(url!.queryParameters, {'subject': 'maths', 'topic': 'all', 'type': 'sprint', 'n': '20'});
    expect(auth, 'Bearer tok');
    expect(prompt(await down().rounds('maths', 'all', 'sprint')), 'a');
  });

  test('401 clears token and profile', () async {
    Store.token = 'bad';
    Store.profile = Profile.fromJson(student(4));
    final api = Api(
        client: MockClient((r) async =>
            http.Response(jsonEncode({'error': 'unauthorized', 'message': 'x'}), 401)));
    await expectLater(api.me(), throwsA(isA<ApiError>().having((e) => e.status, 's', 401)));
    expect(Store.token, isNull);
    expect(Store.profile, isNull);
  });

  test('offline run is queued; flush posts it with the same runId', () async {
    final r = RunSubmit(game: 'sums', score: 9, correct: 8, total: 10, durationMs: 1000);
    final local = await down().submitRun(r);
    expect(local.coinsEarned, 18); // 8 + 5 (>=80%) + 5 (new best)
    final sent = <Map>[];
    final api = Api(client: MockClient((req) async {
      sent.add(jsonDecode(req.body));
      return http.Response(
          jsonEncode({'coinsEarned': 18, 'coins': 18, 'best': 9, 'newBest': true,
            'streak': {'day': 'd', 'count': 1}}),
          200);
    }));
    await api.flushQueue();
    expect(sent.single['runId'], r.runId);
    expect(Store.peekQueue(), isEmpty);
  });

  Map ok() => {
        'coinsEarned': 1, 'coins': 1, 'best': 1, 'newBest': false,
        'streak': {'day': 'd', 'count': 1}
      };

  void queue3() {
    for (final id in ['r1', 'r2', 'r3']) {
      Store.queueRun(RunSubmit(runId: id, game: 'sums', score: 1, correct: 1, total: 1, durationMs: 1).toJson());
    }
  }

  List ids() => Store.peekQueue().map((r) => r['runId']).toList();

  Api statusFor(Map<String, int> codes, [List<List>? seen]) => Api(
      client: MockClient((req) async {
        final id = jsonDecode(req.body)['runId'];
        seen?.add([id, ids()]); // queue as stored at the moment of the post
        final c = codes[id] ?? 200;
        return http.Response(jsonEncode(c == 200 ? ok() : {'error': 'x'}), c);
      }));

  test('flush: 500 on 2nd keeps runs 2 and 3 queued', () async {
    queue3();
    await statusFor({'r2': 500}).flushQueue();
    expect(ids(), ['r2', 'r3']);
  });

  test('flush: 401 keeps remaining runs', () async {
    queue3();
    await statusFor({'r1': 401}).flushQueue();
    expect(ids(), ['r1', 'r2', 'r3']);
  });

  test('flush: 400 run is dropped, later runs still post', () async {
    queue3();
    final seen = <List>[];
    await statusFor({'r1': 400}, seen).flushQueue();
    expect(seen.map((s) => s[0]), ['r1', 'r2', 'r3']);
    expect(ids(), isEmpty);
  });

  test('flush saves queue after each run (kill mid-flush loses nothing)', () async {
    queue3();
    final seen = <List>[];
    await statusFor({}, seen).flushQueue();
    expect(seen[1][1], ['r2', 'r3']); // r1 already gone when r2 is posted
    expect(seen[2][1], ['r3']);
  });

  test('submitRun on 503 queues and returns local result', () async {
    final r = RunSubmit(game: 'sums', score: 9, correct: 8, total: 10, durationMs: 1);
    final res = await statusFor({r.runId: 503}).submitRun(r);
    expect(res.coinsEarned, 18);
    expect(ids(), [r.runId]);
  });

  test('an HTML 200 (captive portal) to POST /runs keeps the run queued, also on flush', () async {
    final portal = Api(client: MockClient((_) async => http.Response('<html>Sign in to Wi-Fi</html>', 200)));
    final r = RunSubmit(game: 'sums', score: 9, correct: 8, total: 10, durationMs: 1);
    expect((await portal.submitRun(r)).coinsEarned, 18); // the local estimate
    expect(ids(), [r.runId]);
    await portal.flushQueue();
    expect(ids(), [r.runId]);
  });

  test('429 slow_down keeps runs queued: submit queues, flush stops and keeps them', () async {
    final r = RunSubmit(game: 'sums', score: 9, correct: 8, total: 10, durationMs: 1);
    final limited = Api(
        client: MockClient((_) async => http.Response(jsonEncode({'error': 'slow_down'}), 429)));
    await limited.submitRun(r);
    expect(ids(), [r.runId]);
    queue3();
    final seen = <List>[];
    await statusFor({r.runId: 429}, seen).flushQueue();
    expect(seen.length, 1); // stopped at the first 429
    expect(ids(), [r.runId, 'r1', 'r2', 'r3']);
  });

  test('submitRun on 400 rethrows and does not queue', () async {
    final r = RunSubmit(game: 'sums', score: 9, correct: 8, total: 10, durationMs: 1);
    await expectLater(statusFor({r.runId: 400}).submitRun(r), throwsA(isA<ApiError>()));
    expect(ids(), isEmpty);
  });

  test('coinsFor', () {
    expect(coinsFor(8, 10, false), 13);
  });

  test('claimChest posts, updates coins and profile.chest; 409 is already_claimed', () async {
    Store.token = 'tok';
    Store.profile = Profile.fromJson(student(4));
    String? path;
    final api = Api(client: MockClient((r) async {
      path = '${r.method} ${r.url.path}';
      return http.Response(
          jsonEncode({'won': 30, 'coins': 130, 'chest': {'day': '2026-11-23', 'streak': 2}}), 200);
    }));
    final r = await api.claimChest();
    expect(path, 'POST /api/v1/me/chest');
    expect([r.won, r.coins, r.streak], [30, 130, 2]);
    expect(Store.coins.value, 130);
    expect(Store.profile!.chestDay, '2026-11-23');
    expect(Store.profile!.chestStreak, 2);
    final dup = Api(
        client: MockClient((_) async => http.Response(jsonEncode({'error': 'already_claimed'}), 409)));
    await expectLater(dup.claimChest(), throwsA(isA<ApiError>().having((e) => e.code, 'code', 'already_claimed')));
    await expectLater(down().claimChest(), throwsA(isA<http.ClientException>()));
  });

  test('buyFace posts the face and takes coins/faces from the response', () async {
    Store.token = 'tok';
    Object? body;
    final api = Api(client: MockClient((r) async {
      body = jsonDecode(r.body);
      return http.Response(
          jsonEncode({'student': {...student(4), 'coins': 10, 'faces': [0, 7]}}), 200);
    }));
    final p = await api.buyFace(7);
    expect(body, {'face': 7});
    expect(p.faces, [0, 7]);
    expect(Store.coins.value, 10);
    expect(Store.unlocked, {0, 7});
    final poor = Api(
        client: MockClient((_) async => http.Response(jsonEncode({'error': 'not_enough_coins'}), 402)));
    await expectLater(poor.buyFace(8), throwsA(isA<ApiError>().having((e) => e.status, 'status', 402)));
  });

  test('chest day/streak: canClaim and streak come from profile.chest (IST days)', () {
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    String d(int back) => now.subtract(Duration(days: back)).toIso8601String().substring(0, 10);
    Map st(String day, int n) => {...student(4), 'chest': {'day': day, 'streak': n}};
    Store.profile = Profile.fromJson(st('', 0));
    expect([Store.canClaim, Store.streak], [true, 0]);
    Store.profile = Profile.fromJson(st(d(0), 3));
    expect([Store.canClaim, Store.streak], [false, 3]);
    Store.profile = Profile.fromJson(st(d(1), 3));
    expect([Store.canClaim, Store.streak], [true, 3]);
    Store.profile = Profile.fromJson(st(d(2), 3));
    expect([Store.canClaim, Store.streak], [true, 0]);
  });

  test('409 email_in_use carries the holder name', () async {
    final api = Api(
        client: MockClient((_) async =>
            http.Response(jsonEncode({'error': 'email_in_use', 'holder': 'Aarav'}), 409)));
    await expectLater(api.sendCode('a@b.com', 'verify'),
        throwsA(isA<ApiError>().having((e) => e.holder, 'holder', 'Aarav')));
    expect(takenEmailCopy('Aarav'), "This email is used by Aarav's account.");
    expect(takenEmailCopy(null), 'This email already has a LevelUp account');
  });

  test('best = max of this phone, the server and the phase 1 game it replaced', () async {
    SharedPreferences.setMockInitialValues({
      'best_maths:quiz': 4, // older per-phone keys
      'best_true-false': 9,
      'profile': jsonEncode(Profile.fromJson({...student(4), 'bests': {}}).toJson()),
    });
    await Store.init();
    expect(Store.best('maths:quiz'), 4); // no server bests: local only
    Store.profile = Profile.fromJson({
      ...student(4),
      'bests': {'maths:quiz': 7, 'sums': 12, 'english:quiz': 3, 'fill-gap': 2},
    });
    expect(Store.best('maths:quiz'), 7); // server beats local
    expect(Store.best('maths:sprint'), 12); // server legacy sums
    expect(Store.best('science:sprint'), 9); // local legacy true-false
    expect(Store.best('english:quiz'), 3);
    expect(Store.best('gk:quiz'), 0);
    expect(Store.record('maths:sprint', 12), isFalse); // not a new best: the server already has 12
    expect(Store.record('maths:sprint', 13), isTrue);
    expect(Store.best('maths:sprint'), 13);
  });

  test('local bests belong to one student; old per-phone bests go to the signed-in one', () async {
    SharedPreferences.setMockInitialValues({
      'best_maths:quiz': 4,
      'profile': jsonEncode(Profile.fromJson({...student(4), 'bests': {}}).toJson()), // id s1
    });
    await Store.init();
    expect(Store.best('maths:quiz'), 4);
    Store.record('english:spell', 6);
    Store.profile = Profile.fromJson({...student(4), 'id': 's2', 'bests': {}}); // a sibling signs in
    expect((Store.best('maths:quiz'), Store.best('english:spell')), (0, 0));
    Store.record('english:spell', 2);
    Store.profile = Profile.fromJson({...student(4), 'bests': {}});
    expect((Store.best('maths:quiz'), Store.best('english:spell')), (4, 6));
  });
}
