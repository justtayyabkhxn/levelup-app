import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/learn/rounds.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map student(int grade) => {'id': 's1', 'name': 'Ana', 'grade': grade};
const qs = [
  {'q': 'id1', 'topic': 't'}
];

Api serve(Object body, [int status = 200]) =>
    Api(client: MockClient((_) async => http.Response(jsonEncode(body), status)));
Api down() => Api(client: MockClient((_) async => throw http.ClientException('down')));

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.profile = Profile.fromJson(student(4));
  });

  test('parses every round type', () {
    final sp = Round.fromJson('sprint', {'prompt': 'p', 'truth': true, 'qs': qs}) as SprintRound;
    expect((sp.truth, sp.qs.single.topic), (true, 't'));
    final opts = {'prompt': 'p', 'options': ['a', 'b', 'c', 'd'], 'answer': 'b', 'qs': qs};
    expect((Round.fromJson('quiz', opts) as QuizRound).answer, 'b');
    expect(Round.fromJson('pop', opts), isA<PopRound>());
    final m = Round.fromJson('match', {
      'pairs': [
        {'left': 'l', 'right': 'r'}
      ],
      'qs': qs
    }) as MatchRound;
    expect(m.pairs.single, ('l', 'r'));
    final so = Round.fromJson('sort', {
      'buckets': ['TRUE', 'FALSE'],
      'cards': [
        {'text': 'x', 'bucket': 1}
      ],
      'qs': qs,
    }) as SortRound;
    expect((so.buckets, so.cards.single), (('TRUE', 'FALSE'), ('x', 1)));
    final o = Round.fromJson('order', {
      'prompt': 'p', 'items': ['b', 'a'], 'answer': ['a', 'b'], 'explanation': 'e', 'qs': qs
    }) as OrderRound;
    expect(o.answer, ['a', 'b']);
    expect(o.explanation, 'e');
    final s = Round.fromJson('spell', {'clue': 'c', 'answer': 'cat', 'qs': qs}) as SpellRound;
    expect(s.answer, 'cat');
  });

  test('catalog parses and falls back to the cache offline', () async {
    final body = {
      'subject': 'gk',
      'grade': 4,
      'topics': [
        {'id': 'a', 'name': 'A', 'count': 9}
      ],
      'types': [
        {'type': 'quiz', 'available': true},
        {'type': 'sort', 'available': false}
      ],
    };
    final c = await serve(body).catalog('gk');
    expect((c.topics.single.name, c.types['quiz'], c.types['sort']), ('A', true, false));
    expect((await down().catalog('gk')).topics.single.count, 9);
    await expectLater(down().catalog('science'), throwsA(isA<ApiError>()));
  });

  test('rounds cache is keyed by grade', () async {
    final body = {
      'rounds': [
        {'clue': 'c', 'answer': 'cat', 'qs': qs}
      ]
    };
    Uri? url;
    final api = Api(client: MockClient((r) async {
      url = r.url;
      return http.Response(jsonEncode(body), 200);
    }));
    expect((await api.rounds('english', 'all', 'spell')).single, isA<SpellRound>());
    expect(url!.query, 'subject=english&topic=all&type=spell&n=20');
    expect(Store.cachedJson('r_english_all_spell_4'), isNotNull);
    expect((await down().rounds('english', 'all', 'spell')).length, 1);
    Store.profile = Profile.fromJson(student(5)); // other grade: no cache
    await expectLater(down().rounds('english', 'all', 'spell'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'offline')));
  });

  test('404 not_enough is an ApiError, not an offline fallback', () async {
    Store.cacheJson('r_gk_all_quiz_4', {'rounds': []}); // a cache exists, must not be used
    await expectLater(
        serve({'error': 'not_enough'}, 404).rounds('gk', 'all', 'quiz'),
        throwsA(isA<ApiError>()
            .having((e) => e.status, 'status', 404)
            .having((e) => e.code, 'code', 'not_enough')));
  });

  test('a sort round with fewer than 2 buckets is a FormatException', () {
    expect(() => Round.fromJson('sort', {'buckets': ['A'], 'cards': [], 'qs': qs}),
        throwsFormatException);
  });

  test('a malformed 200 is bad_response, not offline; a bad cached copy counts as none', () async {
    Store.cacheJson('r_gk_all_quiz_4', {'rounds': []}); // must not be used
    final notJson = Api(client: MockClient((_) async => http.Response('<html>oops</html>', 200)));
    for (final api in [notJson, serve({'rounds': 'nope'})]) {
      await expectLater(api.rounds('gk', 'all', 'quiz'),
          throwsA(isA<ApiError>().having((e) => e.code, 'code', 'bad_response')));
    }
    Store.cacheJson('r_gk_all_quiz_4', {'rounds': 'nope'});
    await expectLater(down().rounds('gk', 'all', 'quiz'),
        throwsA(isA<ApiError>().having((e) => e.code, 'code', 'offline')));
  });

  test('query values are encoded', () async {
    Uri? url;
    final api = Api(client: MockClient((r) async {
      url = r.url;
      return http.Response(jsonEncode({'topics': [], 'types': []}), 200);
    }));
    await api.catalog('gk', topic: 'a&b=c d');
    expect(url!.queryParameters, {'subject': 'gk', 'topic': 'a&b=c d'});
  });

  test('last pick persists', () {
    expect(Store.lastSubject, isNull);
    Store.lastSubject = 'gk';
    Store.lastTopic = 'all';
    Store.lastType = 'quiz';
    expect((Store.lastSubject, Store.lastTopic, Store.lastType), ('gk', 'all', 'quiz'));
  });
}
