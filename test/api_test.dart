import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pixel_arcade/api.dart';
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

Map qs(String id) => {
      'game': 'sums',
      'grade': 4,
      'questions': [
        {'id': id, 'kind': 'mcq', 'prompt': '1+1', 'options': ['1', '2'], 'answer': '2', 'topic': 'add'}
      ],
    };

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

  test('questions hits endpoint with bearer; offline returns cache', () async {
    Store.token = 'tok';
    Store.profile = Profile.fromJson(student(4));
    Uri? url;
    String? auth;
    final api = Api(client: MockClient((r) async {
      url = r.url;
      auth = r.headers['authorization'];
      return http.Response(jsonEncode(qs('a')), 200);
    }));
    expect((await api.questions('sums')).single.id, 'a');
    expect(url!.path, '/api/v1/questions');
    expect(url!.query, 'game=sums&n=20');
    expect(auth, 'Bearer tok');
    expect((await down().questions('sums')).single.id, 'a');
  });

  test('grade 4 cache is not used after grade changes to 7', () async {
    Store.profile = Profile.fromJson(student(4));
    await Api(client: MockClient((r) async => http.Response(jsonEncode(qs('a')), 200)))
        .questions('sums');
    Store.profile = Profile.fromJson(student(7));
    expect(() => down().questions('sums'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'offline')));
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
    expect(Store.takeQueue(), isEmpty);
  });

  test('coinsFor', () {
    expect(coinsFor(8, 10, false), 13);
  });
}
