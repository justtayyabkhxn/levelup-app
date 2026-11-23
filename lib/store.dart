import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'learn/question.dart';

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
  }

  /// Central haptics switch; every buzz in the app checks this.
  static bool get haptics => _p.getBool('haptics') ?? true;
  static set haptics(bool v) => _p.setBool('haptics', v);

  static bool get sound => _p.getBool('sound') ?? true;
  static set sound(bool v) => _p.setBool('sound', v);
  static bool get music => _p.getBool('music') ?? true;
  static set music(bool v) => _p.setBool('music', v);

  static int best(String id) => _p.getInt('best_$id') ?? 0;
  static int plays(String id) => _p.getInt('plays_$id') ?? 0;

  /// Records a finished run. Returns true on a new best.
  static bool record(String id, int score) {
    _p.setInt('plays_$id', plays(id) + 1);
    if (score <= best(id)) return false;
    _p.setInt('best_$id', score);
    return true;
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

  // faces 0..35; face 0 is free
  static Set<int> get unlocked =>
      {0, ...(_p.getStringList('faces') ?? []).map(int.parse)};
  static void unlock(int i) =>
      _p.setStringList('faces', {...unlocked, i}.map((e) => '$e').toList());
  static void pickFace(int i) {
    face.value = i;
    _p.setInt('face', i);
  }

  // daily chest
  static String _day(DateTime d) => '${d.year}-${d.month}-${d.day}';
  static bool get canClaim => _p.getString('claimDay') != _day(DateTime.now());
  static int get streak {
    final last = _p.getString('claimDay');
    final yest = _day(DateTime.now().subtract(const Duration(days: 1)));
    if (last == _day(DateTime.now()) || last == yest) return _p.getInt('streak') ?? 0;
    return 0;
  }

  static int get chestValue => 20 + 10 * (streak % 7);

  /// Claims today's chest, returns coins won.
  static int claim() {
    final v = chestValue;
    _p.setInt('streak', streak + 1);
    _p.setString('claimDay', _day(DateTime.now()));
    addCoins(v);
    return v;
  }

  // account: token, profile, question cache, offline run queue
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

  static void cacheQuestions(String game, int grade, List<Question> qs) =>
      _p.setString('q_${game}_$grade', jsonEncode(qs.map((q) => q.toJson()).toList()));

  static List<Question>? cachedQuestions(String game, int grade) {
    final s = _p.getString('q_${game}_$grade');
    if (s == null) return null;
    try {
      return (jsonDecode(s) as List).map((e) => Question.fromJson(e as Map)).toList();
    } catch (_) {
      return null;
    }
  }

  static void queueRun(Map run) =>
      _p.setStringList('runQueue', [...?_p.getStringList('runQueue'), jsonEncode(run)]);

  static List<Map<String, dynamic>> peekQueue() => (_p.getStringList('runQueue') ?? [])
      .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
      .toList();

  static void setQueue(List<Map> q) => q.isEmpty
      ? _p.remove('runQueue')
      : _p.setStringList('runQueue', q.map(jsonEncode).toList());
}
