import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

/// Everything saved on the phone: coins, best scores, faces, daily streak.
class Store {
  static late SharedPreferences _p;
  static final coins = ValueNotifier<int>(0);
  static final face = ValueNotifier<int>(0);

  /// False after a 401 clears the token; App swaps back to onboarding.
  static final signedIn = ValueNotifier<bool>(false);

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    coins.value = _p.getInt('coins') ?? 0;
    face.value = _p.getInt('face') ?? 0;
    signedIn.value = _p.getString('token') != null;
    // old app versions stored plain `sound` / `music` switches
    if (_p.containsKey('sound')) {
      if (!_p.containsKey('soundOn')) soundOn = _p.getBool('sound') ?? true;
      await _p.remove('sound');
    }
    if (_p.containsKey('music')) {
      if (_p.getBool('music') == false && !_p.containsKey('musicVol')) musicVol = 0;
      await _p.remove('music');
    }
    // phase 1 left a question cache (q_*) and play counts behind
    for (final k in _p.getKeys().where((k) => k.startsWith('q_') || k.startsWith('plays_')).toList()) {
      await _p.remove(k);
    }
    final p = profile;
    if (p != null) _adoptOldBests(p.id);
  }

  /// Central haptics switch; every buzz in the app checks this.
  static bool get haptics => _p.getBool('haptics') ?? true;
  static set haptics(bool v) => _p.setBool('haptics', v);

  static bool get soundOn => _p.getBool('soundOn') ?? true;
  static set soundOn(bool v) => _p.setBool('soundOn', v);
  static double get musicVol => _p.getDouble('musicVol') ?? .6;
  static set musicVol(double v) => _p.setDouble('musicVol', v.clamp(0, 1).toDouble());
  static double get sfxVol => _p.getDouble('sfxVol') ?? .8;
  static set sfxVol(double v) => _p.setDouble('sfxVol', v.clamp(0, 1).toDouble());

  /// Phase 1 games and the game that replaced each (the web's LEGACY_PATHS).
  static const legacyOf = {
    'maths:sprint': 'sums',
    'english:quiz': 'fill-gap',
    'science:sprint': 'true-false',
    'gk:quiz': 'gk-rush',
    'english:spell': 'spell-it',
  };

  /// Best score: the highest of this phone's (for this student), the server's
  /// (web, earlier installs) and the replaced phase 1 game's.
  static int best(String id) {
    final p = profile;
    final server = p?.bests ?? const <String, int>{};
    return [id, ?legacyOf[id]]
        .expand((k) => [_p.getInt(_bestKey(p?.id, k)) ?? 0, server[k] ?? 0])
        .fold(0, max);
  }

  /// Local bests are kept per student, so a second child on the phone starts fresh.
  static String _bestKey(String? student, String id) => 'best/${student ?? ''}/$id';

  /// Records a finished run. Returns true on a new best.
  static bool record(String id, int score) {
    if (score <= best(id)) return false;
    _p.setInt(_bestKey(profile?.id, id), score);
    return true;
  }

  /// Older versions kept one unscoped `best_<game>` per phone. [init] gives any
  /// that remain to whichever student is signed in at that start, so the first
  /// start with any profile takes them all. While nobody is signed in they wait
  /// (unread) for that start.
  static void _adoptOldBests(String student) {
    for (final k in _p.getKeys().where((k) => k.startsWith('best_')).toList()) {
      final to = _bestKey(student, k.substring(5));
      _p.setInt(to, max(_p.getInt(to) ?? 0, _p.getInt(k) ?? 0));
      _p.remove(k);
    }
  }

  /// Server is the source of truth: overwrite the local balance.
  static void setCoins(int n) {
    coins.value = n;
    _p.setInt('coins', n);
  }

  static void addCoins(int n) {
    coins.value += n;
    _p.setInt('coins', coins.value);
  }

  static bool spend(int n) {
    if (coins.value < n) return false;
    addCoins(-n);
    return true;
  }

  // faces 0..35; face 0 is free. Owned faces come from the server profile.
  static Set<int> get unlocked => {0, ...?profile?.faces};
  static void pickFace(int i) {
    face.value = i;
    _p.setInt('face', i);
  }

  // daily chest, from profile.chest; days are IST like the server
  static String _day(DateTime d) =>
      d.toUtc().add(const Duration(hours: 5, minutes: 30)).toIso8601String().substring(0, 10);
  static bool get canClaim => profile?.chestDay != _day(DateTime.now());
  static int get streak {
    final p = profile;
    if (p == null) return 0;
    final now = DateTime.now();
    final ok = p.chestDay == _day(now) || p.chestDay == _day(now.subtract(const Duration(days: 1)));
    return ok ? p.chestStreak : 0;
  }

  // account: token, profile, offline run queue
  static String? get token => _p.getString('token');
  static set token(String? v) =>
      v == null ? _p.remove('token') : _p.setString('token', v);

  static Profile? get profile {
    final s = _p.getString('profile');
    if (s == null) return null;
    try {
      return Profile.fromJson(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }

  static set profile(Profile? v) =>
      v == null ? _p.remove('profile') : _p.setString('profile', jsonEncode(v.toJson()));

  static Future<void> signOut() async {
    await _p.remove('token');
    await _p.remove('profile');
    signedIn.value = false; // the offline run queue is kept on purpose
  }

  static void cacheJson(String key, Map j) => _p.setString(key, jsonEncode(j));

  static Map? cachedJson(String key) {
    final s = _p.getString(key);
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map;
    } catch (_) {
      return null;
    }
  }

  // last pick on the game picker
  static String? get lastSubject => _p.getString('lastSubject');
  static set lastSubject(String? v) =>
      v == null ? _p.remove('lastSubject') : _p.setString('lastSubject', v);
  static String? get lastTopic => _p.getString('lastTopic');
  static set lastTopic(String? v) =>
      v == null ? _p.remove('lastTopic') : _p.setString('lastTopic', v);
  static String? get lastType => _p.getString('lastType');
  static set lastType(String? v) =>
      v == null ? _p.remove('lastType') : _p.setString('lastType', v);

  static void queueRun(Map run) =>
      _p.setStringList('runQueue', [...?_p.getStringList('runQueue'), jsonEncode(run)]);

  static List<Map<String, dynamic>> peekQueue() => (_p.getStringList('runQueue') ?? [])
      .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
      .toList();

  static void setQueue(List<Map> q) => q.isEmpty
      ? _p.remove('runQueue')
      : _p.setStringList('runQueue', q.map(jsonEncode).toList());
}
