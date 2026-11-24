import 'package:flutter/widgets.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'store.dart';

/// The audio engine, behind a seam so tests can watch what music does.
abstract class AudioBackend {
  Future<void> init();
  void playSfx(String name, double vol, double pitch);
  void startMusic(String track, double vol);

  /// Immediate stop (master off) or a short fade (track change).
  void stopMusic({required bool fade});
  void setMusicVolume(double v);
  void pause(bool p);
}

class _SoLoudBackend implements AudioBackend {
  final _s = SoLoud.instance;
  final _src = <String, AudioSource>{};
  /// Music is big (~3 MB a track), so each track loads on its first play and stays cached.
  final _tracks = <String, Future<AudioSource>>{};
  SoundHandle? _music;
  String? _starting; // track being loaded; cleared by stopMusic
  bool _paused = false;
  double _vol = 0;

  @override
  Future<void> init() async {
    await _s.init();
    for (final n in Sfx.sfxNames) {
      _src[n] = await _s.loadAsset('assets/sfx/$n.wav');
    }
  }

  @override
  void playSfx(String name, double vol, double pitch) {
    final h = _s.play(_src[name]!, volume: vol);
    if (pitch != 1) _s.setRelativePlaySpeed(h, pitch);
  }

  @override
  void startMusic(String track, double vol) {
    _starting = track;
    _vol = vol;
    _start(track);
  }

  Future<void> _start(String track) async {
    try {
      final src = await _tracks.putIfAbsent(track, () => _s.loadAsset('assets/music/$track.wav'));
      if (_starting != track) return; // stopped or replaced while loading
      _starting = null;
      final h = _s.play(src, volume: 0, looping: true, paused: _paused);
      _s.fadeVolume(h, _vol, const Duration(milliseconds: 900));
      _music = h;
    } catch (e) {
      _tracks.remove(track);
      if (_starting == track) _starting = null;
      debugPrint('music $track failed: $e');
      Sfx.musicFailed(track);
    }
  }

  @override
  void stopMusic({required bool fade}) {
    _starting = null;
    final old = _music;
    _music = null;
    if (old == null) return;
    if (fade) {
      _s.fadeVolume(old, 0, const Duration(milliseconds: 700));
      _s.scheduleStop(old, const Duration(milliseconds: 750));
    } else {
      _s.stop(old);
    }
  }

  @override
  void setMusicVolume(double v) {
    _vol = v;
    final m = _music;
    if (m != null && _s.getIsValidVoiceHandle(m)) _s.setVolume(m, v);
  }

  @override
  void pause(bool p) {
    _paused = p;
    final m = _music;
    if (m != null && _s.getIsValidVoiceHandle(m)) _s.setPause(m, p);
  }
}

/// Sound effects + music (assets made by tool/gen_sounds.dart).
/// Every call is a silent no-op if audio failed to start or is switched off.
class Sfx {
  static AudioBackend _b = _SoLoudBackend();
  static final _last = <String, int>{};
  static String? _want; // track the screen asked for, kept while master is off
  static String? _playing;
  static bool _ready = false;

  static const sfxNames = [
    'tap', 'click', 'coin', 'good', 'perfect', 'hit', 'jump', 'over',
    'best', 'whoosh', 'unlock', 'tick', 'start', 'chest',
  ];

  static Future<void> init() async {
    try {
      await _b.init();
      _ready = true;
      WidgetsBinding.instance.addObserver(_Lifecycle());
    } catch (e) {
      debugPrint('audio disabled: $e');
    }
  }

  /// Test seam: swap in a fake engine and mark audio ready.
  @visibleForTesting
  static void useBackend(AudioBackend b) {
    _b = b;
    _ready = true;
    _want = _playing = null;
    _last.clear();
  }

  /// Plays an effect. Same effect is rate-limited to once per 35 ms so fast
  /// chains never stack into noise. [pitch] 1 = normal, 1.5 = up a fifth.
  static void play(String name, {double pitch = 1, double vol = 1}) {
    if (!_ready || !Store.soundOn) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[name] ?? 0) < 35) return;
    _last[name] = now;
    _b.playSfx(name, vol * Store.sfxVol, pitch);
  }

  /// Crossfades to a looping track (assets/music: home, maths, english,
  /// science, gk, results, game), or silence with null.
  /// Silent while the master switch is off; the track resumes when it is on.
  static void music(String? track) {
    _want = track;
    if (!_ready) return;
    final t = Store.soundOn ? track : null;
    if (t == _playing) return;
    _b.stopMusic(fade: t != null);
    _playing = t;
    if (t != null) _b.startMusic(t, Store.musicVol);
  }

  /// The backend could not start [track]: forget it, so the next [music] call retries.
  static void musicFailed(String track) {
    if (_playing == track) _playing = null;
  }

  static void setMusicVolume(double v) {
    if (_ready) _b.setMusicVolume(v);
  }

  /// Re-applies every setting immediately (after the Settings screen changes one).
  static void applySettings() {
    music(_want);
    setMusicVolume(Store.musicVol);
  }
}

/// Music stops when the app is backgrounded and resumes on return.
class _Lifecycle with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      Sfx._b.pause(state != AppLifecycleState.resumed);
}
