import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'learn/rounds.dart';
import 'store.dart';

class ApiError implements Exception {
  final int status;
  final String code;
  final String? holder; // first name of the account that owns a taken email
  const ApiError(this.status, this.code, [this.holder]);
  @override
  String toString() => 'ApiError($status, $code)';
}

int _count(Object? s) =>
    s is Map ? (s['count'] as num?)?.toInt() ?? 0 : (s as num?)?.toInt() ?? 0;

class Profile {
  final String id, name;
  final int grade, coins, face, streak;
  final bool emailVerified;
  final String? email;
  final List<int> faces;
  final Map<String, int> bests;
  final String chestDay; // IST day of the last chest claim ('' = never)
  final int chestStreak;
  const Profile({
    required this.id,
    required this.name,
    required this.grade,
    required this.coins,
    required this.face,
    required this.emailVerified,
    required this.faces,
    required this.streak,
    required this.bests,
    this.email,
    this.chestDay = '',
    this.chestStreak = 0,
  });

  factory Profile.fromJson(Map j) => Profile(
        id: '${j['id']}',
        name: '${j['name']}',
        grade: (j['grade'] as num).toInt(),
        coins: (j['coins'] as num?)?.toInt() ?? 0,
        face: (j['face'] as num?)?.toInt() ?? 0,
        emailVerified: j['emailVerified'] == true,
        email: j['email'] as String?,
        faces: ((j['faces'] as List?) ?? []).map((e) => (e as num).toInt()).toList(),
        streak: _count(j['streak']),
        bests: ((j['bests'] as Map?) ?? {})
            .map((k, v) => MapEntry('$k', (v as num).toInt())),
        chestDay: '${(j['chest'] as Map?)?['day'] ?? ''}',
        chestStreak: ((j['chest'] as Map?)?['streak'] as num?)?.toInt() ?? 0,
      );

  Profile copyWith({int? coins, int? face, String? chestDay, int? chestStreak}) => Profile(
        id: id, name: name, grade: grade, email: email,
        coins: coins ?? this.coins,
        face: face ?? this.face,
        emailVerified: emailVerified, faces: faces, streak: streak, bests: bests,
        chestDay: chestDay ?? this.chestDay,
        chestStreak: chestStreak ?? this.chestStreak,
      );

  /// Local persistence; fromJson reads it back (streak as a plain int).
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'grade': grade,
        'coins': coins,
        'face': face,
        'emailVerified': emailVerified,
        'email': ?email,
        'faces': faces,
        'streak': streak,
        'bests': bests,
        'chest': {'day': chestDay, 'streak': chestStreak},
      };
}

String _uuid() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

class RunSubmit {
  final String runId, game;
  final int score, correct, total, durationMs;
  final List<Map<String, dynamic>> answers; // {q, topic, ok}
  RunSubmit({
    String? runId,
    required this.game,
    required this.score,
    required this.correct,
    required this.total,
    required this.durationMs,
    this.answers = const [],
  }) : runId = runId ?? _uuid();

  Map<String, dynamic> toJson() => {
        'runId': runId,
        'game': game,
        'score': score,
        'correct': correct,
        'total': total,
        'durationMs': durationMs,
        'answers': answers,
      };
}

class RunResult {
  final int coinsEarned, coins, best, streak;
  final bool newBest;
  const RunResult(this.coinsEarned, this.coins, this.best, this.newBest, this.streak);

  factory RunResult.fromJson(Map j) => RunResult(
        (j['coinsEarned'] as num).toInt(),
        (j['coins'] as num).toInt(),
        (j['best'] as num).toInt(),
        j['newBest'] == true,
        _count(j['streak']),
      );
}

class ChestResult {
  final int won, coins;
  final String day;
  final int streak;
  const ChestResult(this.won, this.coins, this.day, this.streak);
}

class BoardRow {
  final int rank, face, points;
  final String name;
  const BoardRow(this.rank, this.name, this.face, this.points);
}

/// GET /leaderboard: my class's top 50 for a period, plus my own rank.
class Board {
  final String period;
  final DateTime endsAt;
  final List<BoardRow> rows;
  final int? myRank; // null when unranked or unverified
  final int myPoints;
  const Board(this.period, this.endsAt, this.rows, this.myRank, this.myPoints);

  factory Board.fromJson(Map j) {
    final me = (j['me'] as Map?) ?? {};
    return Board(
      '${j['period']}',
      DateTime.parse('${j['endsAt']}'),
      [
        for (final r in ((j['rows'] as List?) ?? []).cast<Map>())
          BoardRow((r['rank'] as num).toInt(), '${r['name']}', (r['face'] as num?)?.toInt() ?? 0,
              (r['points'] as num).toInt()),
      ],
      (me['rank'] as num?)?.toInt(),
      (me['points'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 409 email_in_use copy; names the account holder when the server sent one.
String takenEmailCopy(String? holder) => holder == null || holder.isEmpty
    ? 'This email already has a LevelUp account'
    : "This email is used by $holder's account.";

/// Same formula as the server.
int coinsFor(int correct, int total, bool newBest) =>
    correct + (total > 0 && correct / total >= 0.8 ? 5 : 0) + (newBest ? 5 : 0);

class Api {
  Api({
    http.Client? client,
    List<String>? bases,
  })  : bases = bases ?? _defaultBases,
        _c = client ?? http.Client();

  /// Primary backend first, then fallbacks. API_BASE overrides the primary.
  static const _defaultBases = [
    String.fromEnvironment('API_BASE', defaultValue: 'https://levelup-fmt.vercel.app'),
    'https://levelup.findmytutorindia.com',
  ];

  static late Api i;
  final http.Client _c;
  final List<String> bases;
  int _active = 0; // index of the backend that last answered

  String get base => bases[_active];

  /// Tries the last working backend, then the others on network failure
  /// (no response at all). Any HTTP response, error or not, is final.
  Future<Map> _send(String method, String path, [Map? body]) async {
    Object? lastErr;
    StackTrace? lastSt;
    for (var n = 0; n < bases.length; n++) {
      final idx = (_active + n) % bases.length;
      try {
        final j = await _sendTo(bases[idx], method, path, body);
        _active = idx;
        return j;
      } on ApiError {
        _active = idx;
        rethrow;
      } catch (e, st) {
        lastErr = e;
        lastSt = st;
      }
    }
    Error.throwWithStackTrace(lastErr!, lastSt!);
  }

  /// Throws ApiError for HTTP errors and for a success body that is not a JSON
  /// object ('bad_response'); network failures propagate as-is.
  Future<Map> _sendTo(String base, String method, String path, [Map? body]) async {
    final req = http.Request(method, Uri.parse('$base/api/v1$path'));
    req.headers['content-type'] = 'application/json';
    final t = Store.token;
    if (t != null) req.headers['authorization'] = 'Bearer $t';
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(
        await _c.send(req).timeout(const Duration(seconds: 15)));
    Map j = {};
    var bad = false;
    try {
      if (res.bodyBytes.isNotEmpty) j = jsonDecode(utf8.decode(res.bodyBytes)) as Map;
    } catch (_) {
      bad = true;
    }
    if (res.statusCode == 401) {
      await Store.signOut();
      throw const ApiError(401, 'unauthorized');
    }
    if (res.statusCode >= 400) {
      throw ApiError(res.statusCode, '${j['error'] ?? 'error'}', j['holder'] as String?);
    }
    if (bad) throw ApiError(res.statusCode, 'bad_response');
    return j;
  }

  /// [path] with [q] as a properly encoded query string.
  static String _q(String path, Map<String, String> q) => '$path?${Uri(queryParameters: q).query}';

  Profile _profile(Map j) =>
      Store.profile = Profile.fromJson(j['student'] as Map);

  Future<Profile> createStudent(String name, int grade,
      {String? email, bool consent = false}) async {
    final j = await _send('POST', '/students', {
      'name': name,
      'grade': grade,
      'email': ?email,
      'consent': consent,
    });
    Store.token = j['token'] as String;
    return _profile(j);
  }

  Future<Profile> me() async => _profile(await _send('GET', '/me'));

  Future<Profile> update({String? name, int? grade, int? face}) async =>
      _profile(await _send('PATCH', '/me', {
        'name': ?name,
        'grade': ?grade,
        'face': ?face,
      }));

  /// Opens today's chest on the server (once per IST day); updates coins and profile.
  Future<ChestResult> claimChest() async {
    final j = await _send('POST', '/me/chest');
    final c = j['chest'] as Map;
    final r = ChestResult((j['won'] as num).toInt(), (j['coins'] as num).toInt(),
        '${c['day']}', (c['streak'] as num).toInt());
    Store.setCoins(r.coins);
    final p = Store.profile;
    if (p != null) Store.profile = p.copyWith(coins: r.coins, chestDay: r.day, chestStreak: r.streak);
    return r;
  }

  /// Buys a face for 50 coins; the server owns the balance and the faces list.
  Future<Profile> buyFace(int face) async {
    final p = _profile(await _send('POST', '/me/faces', {'face': face}));
    Store.setCoins(p.coins);
    return p;
  }

  /// Topics and available game types for a subject at the student's grade.
  /// [topic] narrows `types` to that topic. Offline falls back to the cache.
  Future<Catalog> catalog(String subject, {String topic = 'all'}) =>
      _cached('c_${subject}_${topic}_${Store.profile?.grade ?? 0}',
          _q('/catalog', {'subject': subject, 'topic': topic}), Catalog.fromJson);

  /// Leaderboard for 'week' or 'month'; offline falls back to the last board.
  /// [live]: from the network or not at all (no stale board). [fresh] (implies
  /// live): the server skips its cache too, for the board right after a run.
  Future<Board> leaderboard(String period, {bool live = false, bool fresh = false}) => _cached(
      'lb_${period}_${Store.profile?.id}_${Store.profile?.grade ?? 0}',
      _q('/leaderboard', {'period': period, if (fresh) 'fresh': '1'}),
      Board.fromJson,
      fallback: !live && !fresh);

  /// Claims last week's leaderboard reward (idempotent on the server) and
  /// takes the server's coin balance.
  Future<({int won, int? rank})> claimRewards() async {
    final j = await _send('POST', '/me/rewards');
    final coins = (j['coins'] as num).toInt();
    Store.setCoins(coins);
    final p = Store.profile;
    if (p != null) Store.profile = p.copyWith(coins: coins);
    return (won: (j['won'] as num).toInt(), rank: (j['rank'] as num?)?.toInt());
  }

  /// Rounds for a game. 404 not_enough comes through as ApiError(404, 'not_enough').
  Future<List<Round>> rounds(String subject, String topic, String type) => _cached(
      'r_${subject}_${topic}_${type}_${Store.profile?.grade ?? 0}',
      _q('/rounds', {'subject': subject, 'topic': topic, 'type': type, 'n': '20'}),
      (j) => (j['rounds'] as List).map((r) => Round.fromJson(type, r as Map)).toList());

  /// GET [path], parse and cache the raw JSON under [key]. A body that does not
  /// parse is ApiError(200, 'bad_response'). On a network failure parse the
  /// cached copy ([fallback]); no usable copy is ApiError(0, 'offline').
  Future<T> _cached<T>(String key, String path, T Function(Map) parse,
      {bool fallback = true}) async {
    final Map j;
    try {
      j = await _send('GET', path);
    } on ApiError {
      rethrow;
    } catch (_) {
      final c = fallback ? Store.cachedJson(key) : null;
      if (c != null) {
        try {
          return parse(c);
        } catch (_) {} // a bad cached copy counts as none
      }
      throw const ApiError(0, 'offline');
    }
    final T v;
    try {
      v = parse(j);
    } catch (_) {
      throw const ApiError(200, 'bad_response');
    }
    Store.cacheJson(key, j);
    return v;
  }

  /// Worth keeping and retrying later: server hiccups, not a bad request. A
  /// body that is not our JSON (captive-portal HTML, a redirect page) too.
  static bool _retryable(ApiError e) =>
      e.code == 'bad_response' ||
      e.status == 401 || e.status == 408 || e.status == 429 || e.status >= 500;

  Future<RunResult> submitRun(RunSubmit run) async {
    try {
      return RunResult.fromJson(await _send('POST', '/runs', run.toJson()));
    } catch (e) {
      if (e is ApiError && !_retryable(e)) rethrow;
      Store.queueRun(run.toJson());
      final best = Store.best(run.game);
      final nb = run.score > best;
      final earned = coinsFor(run.correct, run.total, nb);
      return RunResult(earned, Store.coins.value + earned, nb ? run.score : best, nb,
          Store.profile?.streak ?? 0);
    }
  }

  /// Posts queued runs one by one (same runId, so the server dedupes) and
  /// saves the queue after each, so a kill mid-flush loses nothing. Stops at
  /// the first retryable failure (network, 401, 408, 429, 5xx, bad_response); other 4xx runs
  /// are dropped.
  Future<void> flushQueue() async {
    final q = Store.peekQueue();
    while (q.isNotEmpty) {
      try {
        await _send('POST', '/runs', q.first);
      } on ApiError catch (e) {
        if (_retryable(e)) return;
        debugPrint('dropping run ${q.first['runId']}: $e');
      } catch (_) {
        return;
      }
      q.removeAt(0);
      Store.setQueue(q);
    }
  }

  Future<void> sendCode(String email, String purpose) =>
      _send('POST', '/auth/code', {'email': email, 'purpose': purpose});

  Future<Profile> verify(String email, String code, String purpose) async {
    final j = await _send(
        'POST', '/auth/verify', {'email': email, 'code': code, 'purpose': purpose});
    if (j['token'] != null) Store.token = j['token'] as String;
    return _profile(j);
  }
}
