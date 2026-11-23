import 'package:flutter/widgets.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'store.dart';

/// Sound effects + music (assets made by tool/gen_sounds.dart).
/// Every call is a silent no-op if audio failed to start or is switched off.
class Sfx {
  static final _s = SoLoud.instance;
  static final _src = <String, AudioSource>{};
  static final _last = <String, int>{};
  static final _tracks = <String, AudioSource>{};
  static SoundHandle? _music;
  static String? _track;
  static bool _ready = false;

  static const _names = [
    'tap', 'click', 'coin', 'good', 'perfect', 'hit', 'jump', 'over',
    'best', 'whoosh', 'unlock', 'tick', 'start', 'chest',
  ];
  static const musicVolume = .38;

  static Future<void> init() async {
    try {
      await _s.init();
      for (final n in _names) {
        _src[n] = await _s.loadAsset('assets/sfx/$n.wav');
      }
      for (final t in ['home', 'game']) {
        _tracks[t] = await _s.loadAsset('assets/music/$t.wav');
      }
      _ready = true;
      WidgetsBinding.instance.addObserver(_Lifecycle());
    } catch (e) {
      debugPrint('audio disabled: $e');
    }
  }

  /// Plays an effect. Same effect is rate-limited to once per 35 ms so fast
  /// chains never stack into noise. [pitch] 1 = normal, 1.5 = up a fifth.
  static void play(String name, {double pitch = 1, double vol = 1}) {
    if (!_ready || !Store.sound) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[name] ?? 0) < 35) return;
    _last[name] = now;
    final h = _s.play(_src[name]!, volume: vol);
    if (pitch != 1) _s.setRelativePlaySpeed(h, pitch);
  }

  /// Crossfades to a looping track ('home' / 'game'), or silence with null.
  static void music(String? track) {
    if (!_ready) return;
    if (!Store.music) track = null;
    if (track == _track && (_music == null) == (track == null)) return;
    final old = _music;
    if (old != null) {
      _s.fadeVolume(old, 0, const Duration(milliseconds: 700));
      _s.scheduleStop(old, const Duration(milliseconds: 750));
    }
    _track = track;
    _music = null;
    if (track == null) return;
    final h = _s.play(_tracks[track]!, volume: 0, looping: true);
    _s.fadeVolume(h, musicVolume, const Duration(milliseconds: 900));
    _music = h;
  }

  /// Re-applies the music switch (after toggling it).
  static void refreshMusic(String track) {
    _track = null;
    music(track);
  }

  static void _pause(bool p) {
    final m = _music;
    if (_ready && m != null && _s.getIsValidVoiceHandle(m)) _s.setPause(m, p);
  }
}

/// Music stops when the app is backgrounded and resumes on return.
class _Lifecycle with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      Sfx._pause(state != AppLifecycleState.resumed);
}
