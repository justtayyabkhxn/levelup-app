// Synthesizes every sound effect and both music loops as WAV files.
// Run: dart run tool/gen_sounds.dart   (writes assets/sfx/*.wav, assets/music/*.wav)
//
// Warm chiptune: band-limited squares (PolyBLEP), triangles, filtered noise,
// exponential envelopes, one-pole low-pass, echo on the lead. Music loops are
// rendered on a circular buffer so they loop seamlessly (echo tails wrap).
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const sr = 44100;
final _rng = Random(7);

double mtof(num m) => 440 * pow(2, (m - 69) / 12).toDouble();

enum W { sq, tri, sine, noise }

double _blep(double t, double dt) {
  if (t < dt) {
    t /= dt;
    return t + t - t * t - 1;
  }
  if (t > 1 - dt) {
    t = (t - 1) / dt;
    return t * t + t + t + 1;
  }
  return 0;
}

/// Adds one note into [b] starting at [t0] seconds.
/// a = attack, d = decay time-constant (0 = flat), s = sustain level,
/// r = release, f2 = exponential slide target, lp = low-pass cutoff (Hz).
void tone(Float64List b, double t0, double dur,
    {required double f,
    double? f2,
    W w = W.sq,
    double vol = .3,
    double duty = .5,
    double a = .004,
    double d = 0,
    double s = 1,
    double r = .03,
    double vib = 0,
    double vibRate = 5.5,
    double lp = 0,
    bool wrap = false}) {
  final n = ((dur + r) * sr).ceil(), start = (t0 * sr).round();
  final alpha = lp > 0 ? 1 - exp(-2 * pi * lp / sr) : 1.0;
  var ph = 0.0, y = 0.0, nz = 0.0;
  for (var i = 0; i < n; i++) {
    final tt = i / sr;
    var env = tt < a ? tt / a : (d > 0 ? s + (1 - s) * exp(-(tt - a) / d) : 1.0);
    if (tt > dur) env *= max(0, 1 - (tt - dur) / r);
    var fr = f2 == null ? f : f * pow(f2 / f, min(tt / dur, 1)).toDouble();
    if (vib > 0 && tt > .08) fr *= 1 + vib * sin(2 * pi * vibRate * tt);
    final dt = fr / sr;
    double x;
    switch (w) {
      case W.sq:
        x = (ph < duty ? 1.0 : -1.0) + _blep(ph, dt) - _blep((ph - duty) % 1, dt);
      case W.tri:
        x = 4 * (ph - .5).abs() - 1;
      case W.sine:
        x = sin(2 * pi * ph);
      case W.noise:
        x = nz;
    }
    ph += dt;
    if (ph >= 1) {
      ph -= 1;
      nz = _rng.nextDouble() * 2 - 1;
    }
    if (w == W.noise && fr >= sr / 2) nz = _rng.nextDouble() * 2 - 1;
    y += (x - y) * alpha;
    var k = start + i;
    if (wrap) {
      k %= b.length;
    } else if (k >= b.length) {
      break;
    }
    b[k] += y * env * vol;
  }
}

// ---------------------------------------------------------------- drums

void kick(Float64List b, double t, double vol, {bool wrap = false}) {
  tone(b, t, .16, f: 150, f2: 42, w: W.sine, vol: vol, a: .001, d: .09, s: 0, r: .04, wrap: wrap);
  tone(b, t, .008, f: sr / 2, w: W.noise, vol: vol * .25, a: .0005, r: .004, lp: 3000, wrap: wrap);
}

void snare(Float64List b, double t, double vol, {bool wrap = false}) {
  tone(b, t, .12, f: sr / 2, w: W.noise, vol: vol, a: .001, d: .05, s: 0, r: .05, lp: 5500, wrap: wrap);
  tone(b, t, .06, f: 200, f2: 160, w: W.tri, vol: vol * .6, a: .001, d: .04, s: 0, r: .03, wrap: wrap);
}

void hat(Float64List b, double t, double vol, {bool wrap = false, double len = .03}) {
  // white noise minus its low-passed self ~ high-pass
  final tmp = Float64List(((len + .03) * sr).ceil());
  tone(tmp, 0, len, f: sr / 2, w: W.noise, vol: 1, a: .0005, d: len / 2, s: 0, r: .02);
  var lo = 0.0;
  final start = (t * sr).round();
  for (var i = 0; i < tmp.length; i++) {
    lo += (tmp[i] - lo) * .35;
    var k = start + i;
    if (wrap) {
      k %= b.length;
    } else if (k >= b.length) {
      break;
    }
    b[k] += (tmp[i] - lo) * vol;
  }
}

/// Feedback echo of [dry] mixed into [out]; circular when [wrap] (seamless loops).
void echoInto(Float64List dry, Float64List out, double delay, double fb, double mix,
    {bool wrap = true}) {
  final dl = (delay * sr).round();
  final wet = Float64List(dry.length);
  // run around the loop a few times so the feedback reaches steady state
  for (var pass = 0; pass < (wrap ? 4 : 1); pass++) {
    for (var i = 0; i < dry.length; i++) {
      final j = i - dl;
      final prev = j >= 0 ? wet[j] : (wrap ? wet[j + dry.length] : 0.0);
      final src = j >= 0 ? dry[j] : (wrap ? dry[j + dry.length] : 0.0);
      wet[i] = (src + prev) * fb;
    }
  }
  for (var i = 0; i < out.length; i++) {
    out[i] += dry[i] + wet[i] * mix;
  }
}

// ---------------------------------------------------------------- output

void writeWav(String path, Float64List b, {double gain = 1}) {
  final n = b.length;
  final data = ByteData(44 + n * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  data.setUint32(4, 36 + n * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, sr, Endian.little);
  data.setUint32(28, sr * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    // soft clip: transparent below ~0.6, rounds off peaks
    final x = b[i] * gain;
    final y = x.abs() < .6 ? x : x.sign * (.6 + .4 * _tanh((x.abs() - .6) / .4));
    data.setInt16(44 + i * 2, (y.clamp(-1, 1) * 32000).round(), Endian.little);
  }
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(data.buffer.asUint8List());
}

double _tanh(double x) {
  final e = exp(2 * x);
  return (e - 1) / (e + 1);
}

Float64List buf(double sec) => Float64List((sec * sr).ceil());

// ---------------------------------------------------------------- sfx

void sfx() {
  final out = <String, Float64List>{};

  // soft UI tap
  var b = buf(.09);
  tone(b, 0, .035, f: 1046, f2: 1318, w: W.tri, vol: .32, a: .002, r: .04);
  tone(b, 0, .02, f: 2093, w: W.sine, vol: .08, a: .001, r: .02);
  out['tap'] = b;

  // tiny button click
  b = buf(.04);
  tone(b, 0, .012, f: 1800, w: W.sq, duty: .25, vol: .12, r: .015, lp: 5000);
  out['click'] = b;

  // coin: two-note chirp
  b = buf(.32);
  tone(b, 0, .06, f: mtof(83), w: W.sq, vol: .17, r: .008, lp: 7000);
  tone(b, .06, .2, f: mtof(88), w: W.sq, vol: .17, d: .1, s: 0, r: .06, lp: 7000);
  out['coin'] = b;

  // good / bump: bright upward sweep
  b = buf(.16);
  tone(b, 0, .09, f: 523, f2: 1046, w: W.tri, vol: .34, r: .05);
  tone(b, 0, .09, f: 523, f2: 1046, w: W.sq, duty: .125, vol: .05, r: .05, lp: 6000);
  out['good'] = b;

  // perfect: arpeggio with echo
  b = buf(.7);
  final notes = [84, 88, 91, 96];
  for (var i = 0; i < 4; i++) {
    final last = i == 3;
    tone(b, i * .05, last ? .22 : .045,
        f: mtof(notes[i]), w: W.sq, duty: .25, vol: .14, d: last ? .15 : 0, s: last ? .2 : 1,
        r: .06, vib: last ? .008 : 0, lp: 8000);
  }
  var e = buf(.7);
  echoInto(b, e, .09, .35, .6, wrap: false);
  out['perfect'] = e;

  // hit: crunchy noise + falling tone
  b = buf(.3);
  tone(b, 0, .12, f: sr / 2, w: W.noise, vol: .28, a: .001, d: .04, s: 0, r: .05, lp: 2600);
  tone(b, 0, .18, f: 240, f2: 55, w: W.sq, vol: .2, a: .001, d: .1, s: .2, r: .05, lp: 1800);
  out['hit'] = b;

  // jump: quick rising square
  b = buf(.16);
  tone(b, 0, .1, f: 330, f2: 880, w: W.sq, duty: .125, vol: .14, r: .04, lp: 6000);
  out['jump'] = b;

  // game over: gentle descending phrase
  b = buf(1.3);
  final over = [79, 76, 72, 67];
  for (var i = 0; i < 4; i++) {
    final last = i == 3;
    tone(b, i * .14, last ? .45 : .12,
        f: mtof(over[i]), w: W.sq, vol: .16, d: last ? .3 : 0, s: last ? .3 : 1,
        r: last ? .25 : .03, vib: last ? .015 : 0, lp: 3500);
    tone(b, i * .14, last ? .45 : .12, f: mtof(over[i] - 12), w: W.tri, vol: .14, r: last ? .25 : .03);
  }
  out['over'] = b;

  // new best: fanfare
  b = buf(1.5);
  for (var i = 0; i < 3; i++) {
    tone(b, i * .08, .07, f: mtof([72, 76, 79][i]), w: W.sq, duty: .25, vol: .15, r: .02, lp: 7000);
  }
  for (final m in [84, 88, 91]) {
    tone(b, .26, .6, f: mtof(m), w: W.sq, vol: .08, d: .4, s: .4, r: .3, vib: .01, lp: 5000);
  }
  tone(b, .26, .6, f: mtof(60), w: W.tri, vol: .2, d: .4, s: .4, r: .3);
  e = buf(1.5);
  echoInto(b, e, .12, .3, .5, wrap: false);
  out['best'] = e;

  // whoosh: filtered noise sweep for screen transitions
  b = buf(.42);
  const steps = 14;
  for (var i = 0; i < steps; i++) {
    final k = i / (steps - 1);
    final cutoff = 500 + 3500 * sin(k * pi);
    tone(b, k * .3, .04, f: sr / 2, w: W.noise, vol: .1 * sin(k * pi) + .02, a: .02, r: .04, lp: cutoff);
  }
  out['whoosh'] = b;

  // unlock: sparkly run up the pentatonic
  b = buf(1.1);
  final run = [84, 86, 88, 91, 93, 96, 98, 100];
  for (var i = 0; i < run.length; i++) {
    tone(b, i * .045, .08, f: mtof(run[i]), w: W.tri, vol: .2, r: .05);
    tone(b, i * .045, .05, f: mtof(run[i]), w: W.sq, duty: .125, vol: .05, r: .04, lp: 7000);
  }
  tone(b, .38, .4, f: mtof(100), w: W.sine, vol: .12, d: .2, s: .3, r: .2, vib: .02, vibRate: 9);
  e = buf(1.1);
  echoInto(b, e, .1, .3, .5, wrap: false);
  out['unlock'] = e;

  // tick: face roulette
  b = buf(.03);
  tone(b, 0, .01, f: 1568, w: W.sq, vol: .1, r: .01, lp: 6000);
  out['tick'] = b;

  // start: "ready-go"
  b = buf(.3);
  tone(b, 0, .07, f: mtof(79), w: W.tri, vol: .3, r: .02);
  tone(b, .09, .12, f: mtof(84), w: W.tri, vol: .3, d: .08, s: .3, r: .06);
  tone(b, .09, .12, f: mtof(84), w: W.sq, duty: .25, vol: .06, r: .06, lp: 6000);
  out['start'] = b;

  // chest: cascade of coins
  b = buf(1.0);
  for (var i = 0; i < 6; i++) {
    final t = i * .08;
    tone(b, t, .05, f: mtof(83 + i * 2), w: W.sq, vol: .13, r: .008, lp: 7000);
    tone(b, t + .05, .15, f: mtof(88 + i * 2), w: W.sq, vol: .13, d: .08, s: 0, r: .05, lp: 7000);
  }
  out['chest'] = b;

  out.forEach((k, v) => writeWav('assets/sfx/$k.wav', v));
  stdout.writeln('sfx: ${out.keys.join(', ')}');
}

// ---------------------------------------------------------------- music

typedef Chord = (int root, bool minor);
List<int> triad(Chord c) => [c.$1, c.$1 + (c.$2 ? 3 : 4), c.$1 + 7];

void home() {
  const bpm = 96.0, bars = 16;
  const st = 60 / bpm / 4; // one 16th
  final len = bars * 16 * st;
  final rest = buf(len), lead = buf(len), mix = buf(len);
  final chords = <Chord>[(57, true), (53, false), (48, false), (55, false), (57, true), (53, false), (48, false), (52, false)];
  final melody = [
    [[0, 76, 4], [4, 74, 2], [6, 72, 2], [8, 69, 6]],
    [[0, 72, 2], [2, 74, 2], [4, 76, 4], [8, 79, 2], [10, 76, 2], [12, 74, 4]],
    [[0, 76, 4], [4, 79, 4], [8, 81, 6]],
    [[0, 79, 2], [2, 76, 2], [4, 74, 4], [8, 71, 8]],
    [[0, 81, 4], [4, 79, 2], [6, 76, 2], [8, 74, 4], [12, 76, 4]],
    [[0, 72, 4], [4, 69, 4], [8, 72, 2], [10, 74, 2], [12, 76, 4]],
    [[0, 79, 6], [6, 76, 2], [8, 74, 4], [12, 72, 4]],
    [[0, 71, 4], [4, 74, 4], [8, 76, 8]],
  ];
  for (var bar = 0; bar < bars; bar++) {
    final c = chords[bar % 8], t0 = bar * 16 * st, second = bar >= 8;
    final tones = triad(c);
    // warm pad
    for (final m in tones) {
      tone(rest, t0, 16 * st - .05, f: mtof(m + 12), w: W.sq, vol: .035, a: .25, r: .35, lp: 900, wrap: true);
    }
    // bass, syncopated
    for (final (s, l) in [(0, 4), (6, 2), (8, 4), (14, 2)]) {
      tone(rest, t0 + s * st, l * st * .9, f: mtof(c.$1 - 12), w: W.tri, vol: .3, d: .25, s: .5, r: .05, lp: 1400, wrap: true);
    }
    // plucky arp in 8ths
    final arp = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[0] + 24];
    for (var s = 0; s < 16; s += 2) {
      tone(rest, t0 + s * st, st * 1.6, f: mtof(arp[(s ~/ 2) % 4]), w: W.sq, duty: .25, vol: .05, d: .07, s: .15, r: .06, lp: 3200, wrap: true);
    }
    // soft drums
    kick(rest, t0, .42, wrap: true);
    kick(rest, t0 + 10 * st, .3, wrap: true);
    if (second) {
      snare(rest, t0 + 4 * st, .1, wrap: true);
      snare(rest, t0 + 12 * st, .1, wrap: true);
    }
    for (var s = 2; s < 16; s += 4) {
      hat(rest, t0 + s * st, .05, wrap: true);
    }
    // lead
    for (final n in melody[bar % 8]) {
      tone(lead, t0 + n[0] * st, n[2] * st * .92,
          f: mtof(n[1]), w: W.sq, duty: .25, vol: .1, a: .01, d: .3, s: .55, r: .1, vib: .006, lp: 4200, wrap: true);
      if (second) {
        tone(lead, t0 + n[0] * st, n[2] * st * .92, f: mtof(n[1] - 12), w: W.tri, vol: .08, a: .01, r: .1, wrap: true);
      }
    }
  }
  echoInto(lead, mix, st * 3, .32, .55);
  for (var i = 0; i < mix.length; i++) {
    mix[i] += rest[i];
  }
  writeWav('assets/music/home.wav', mix, gain: .9);
}

void game() {
  const bpm = 128.0, bars = 16;
  const st = 60 / bpm / 4;
  final len = bars * 16 * st;
  final rest = buf(len), lead = buf(len), mix = buf(len);
  final chords = <Chord>[(48, true), (44, false), (51, false), (46, false)];
  final hook = [
    [[0, 79, 2], [3, 79, 1], [4, 82, 2], [6, 79, 2], [8, 77, 2], [10, 75, 2], [12, 72, 4]],
    [[0, 75, 2], [2, 77, 2], [4, 79, 4], [8, 75, 2], [10, 72, 2], [12, 70, 4]],
    [[0, 79, 2], [2, 82, 2], [4, 84, 4], [8, 82, 2], [10, 79, 2], [12, 77, 4]],
    [[0, 75, 2], [2, 77, 2], [4, 74, 4], [8, 70, 4], [12, 74, 4]],
  ];
  for (var bar = 0; bar < bars; bar++) {
    final c = chords[bar % 4], t0 = bar * 16 * st;
    final tones = triad(c);
    final intro = bar < 4;
    // driving octave bass
    for (var s = 0; s < 16; s += 2) {
      final m = c.$1 - 12 + ((s ~/ 2).isOdd ? 12 : 0);
      tone(rest, t0 + s * st, st * 1.7, f: mtof(m), w: W.sq, vol: .13, d: .12, s: .5, r: .03, lp: 950, wrap: true);
      tone(rest, t0 + s * st, st * 1.7, f: mtof(m), w: W.tri, vol: .14, r: .03, wrap: true);
    }
    // 16th arp
    final arp = [tones[0] + 24, tones[1] + 24, tones[2] + 24, tones[1] + 24];
    for (var s = 0; s < 16; s++) {
      tone(rest, t0 + s * st, st * .9, f: mtof(arp[s % 4]), w: W.sq, duty: .125, vol: intro ? .05 : .035, d: .05, s: .1, r: .03, lp: 3600, wrap: true);
    }
    // drums
    for (var s = 0; s < 16; s += 4) {
      kick(rest, t0 + s * st, .48, wrap: true);
    }
    if (!intro) {
      snare(rest, t0 + 4 * st, .2, wrap: true);
      snare(rest, t0 + 12 * st, .2, wrap: true);
    }
    for (var s = 2; s < 16; s += 2) {
      hat(rest, t0 + s * st, s % 4 == 2 ? .06 : .035, wrap: true, len: s % 4 == 2 ? .06 : .025);
    }
    // lead hook after the intro
    if (!intro) {
      final bright = bar >= 12;
      for (final n in hook[bar % 4]) {
        tone(lead, t0 + n[0] * st, n[2] * st * .9,
            f: mtof(n[1]), w: W.sq, duty: bright ? .5 : .25, vol: bright ? .085 : .1, a: .006, d: .2, s: .6, r: .07, vib: .005, lp: 4800, wrap: true);
        if (bar >= 8) {
          tone(lead, t0 + n[0] * st, n[2] * st * .9, f: mtof(n[1] - 12), w: W.tri, vol: .08, r: .07, wrap: true);
        }
      }
    }
  }
  echoInto(lead, mix, st * 3, .28, .45);
  for (var i = 0; i < mix.length; i++) {
    mix[i] += rest[i];
  }
  writeWav('assets/music/game.wav', mix, gain: .85);
}

void main() {
  sfx();
  home();
  game();
  stdout.writeln('music: home.wav, game.wav');
}
