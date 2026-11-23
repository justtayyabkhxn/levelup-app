// Synthesizes every sound effect and all music loops as WAV files.
// Run: dart run tool/gen_sounds.dart   (writes assets/sfx/*.wav, assets/music/*.wav)
//      dart run tool/gen_sounds.dart --web <dir>   (also writes mono 22050 Hz
//      copies to <dir>/sfx/ and <dir>/music/)
// Prints peak / RMS / loop-seam delta for every file it writes.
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
/// r = release, f2 = exponential slide target (reached after [glide] s,
/// default the whole note), lp = low-pass cutoff (Hz).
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
    double? glide,
    double lp = 0,
    bool wrap = false}) {
  final n = ((dur + r) * sr).ceil(), start = (t0 * sr).round();
  final alpha = lp > 0 ? 1 - exp(-2 * pi * lp / sr) : 1.0;
  var ph = 0.0, y = 0.0, nz = 0.0;
  for (var i = 0; i < n; i++) {
    final tt = i / sr;
    var env = tt < a ? tt / a : (d > 0 ? s + (1 - s) * exp(-(tt - a) / d) : 1.0);
    if (tt > dur) env *= max(0, 1 - (tt - dur) / r);
    var fr = f2 == null ? f : f * pow(f2 / f, min(tt / (glide ?? dur), 1)).toDouble();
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

void clap(Float64List b, double t, double vol, {bool wrap = false}) {
  // three quick bursts then a short tail, low-passed so it never gets harsh
  for (var i = 0; i < 3; i++) {
    tone(b, t + i * .009, .005, f: sr / 2, w: W.noise, vol: vol, a: .0005, r: .004, lp: 3200, wrap: wrap);
  }
  tone(b, t + .027, .08, f: sr / 2, w: W.noise, vol: vol * .8, a: .001, d: .035, s: 0, r: .04, lp: 2800, wrap: wrap);
}

void tom(Float64List b, double t, double f, double vol, {bool wrap = false}) {
  tone(b, t, .2, f: f, f2: f * .62, w: W.sine, vol: vol, a: .001, d: .12, s: 0, r: .06, wrap: wrap);
  tone(b, t, .01, f: sr / 2, w: W.noise, vol: vol * .2, a: .0005, r: .01, lp: 2500, wrap: wrap);
}

/// [hits] snares [gap] s apart, swelling from [v0] to [v1].
void roll(Float64List b, double t, int hits, double gap, double v0, double v1, {bool wrap = false}) {
  for (var i = 0; i < hits; i++) {
    snare(b, t + i * gap, v0 + (v1 - v0) * i / max(1, hits - 1), wrap: wrap);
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

/// Every file written this run: path -> final samples in [-1, 1].
final written = <String, Float64List>{};

/// Applies [gain] and a soft clip, writes 16-bit mono at [sr] and records the result.
void writeWav(String path, Float64List b, {double gain = 1}) {
  final y = Float64List(b.length);
  for (var i = 0; i < b.length; i++) {
    // soft clip: transparent below ~0.6, rounds off peaks
    final x = b[i] * gain;
    final c = x.abs() < .6 ? x : x.sign * (.6 + .4 * _tanh((x.abs() - .6) / .4));
    y[i] = c.clamp(-1, 1) * 32000 / 32768;
  }
  written[path] = y;
  writePcm(path, y, sr);
}

/// Writes samples in [-1, 1] as a 16-bit mono WAV at [rate].
void writePcm(String path, Float64List y, int rate) {
  final n = y.length;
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
  data.setUint32(24, rate, Endian.little);
  data.setUint32(28, rate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  str(36, 'data');
  data.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    data.setInt16(44 + i * 2, (y[i] * 32768).round().clamp(-32768, 32767), Endian.little);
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

// ---------------------------------------------------------------- subject music
//
// Melodies are lists of bars; a bar is a list of notes [step, midi, length]
// in 16th steps. An optional 4th value is a midi pitch the note bends from.

typedef Bar = List<List<int>>;

/// Time of 16th [s]; [swing] (fraction of a 16th) delays the off-beat 8ths.
double at(int s, double st, [double swing = 0]) => (s + (s % 4 == 2 ? swing : 0)) * st;

/// Plays one bar of notes into [b] (always circular, for loops).
void playBar(Float64List b, Bar notes, double t0, double st,
    {required W w,
    required double vol,
    double duty = .25,
    double a = .01,
    double d = 0,
    double s = 1,
    double r = .08,
    double vib = 0,
    double vibRate = 5.5,
    double lp = 0,
    int transpose = 0,
    double gate = .9,
    double swing = 0}) {
  for (final n in notes) {
    final from = n.length > 3 ? n[3] : null;
    tone(b, t0 + at(n[0], st, swing), n[2] * st * gate,
        f: mtof((from ?? n[1]) + transpose),
        f2: from == null ? null : mtof(n[1] + transpose),
        glide: .07,
        w: w, vol: vol, duty: duty, a: a, d: d, s: s, r: r, vib: vib, vibRate: vibRate, lp: lp, wrap: true);
  }
}

/// Echoes [lead] over [rest] and writes assets/music/[name].wav.
void finish(String name, Float64List rest, Float64List lead, double delay, double fb, double wet, double gain) {
  final mix = Float64List(rest.length);
  echoInto(lead, mix, delay, fb, wet);
  for (var i = 0; i < mix.length; i++) {
    mix[i] += rest[i];
  }
  writeWav('assets/music/$name.wav', mix, gain: gain);
}

// maths: 112 BPM, D minor (dorian) funk. A = hook, B = higher riff + counter line.
void maths() {
  const bpm = 112.0, bars = 16, st = 60 / bpm / 4;
  final rest = buf(bars * 16 * st), lead = buf(bars * 16 * st);
  final chords = <Chord>[(50, true), (50, true), (55, false), (55, false), (46, false), (48, false), (50, true), (45, false)];
  final Bar fillA = [[0, 73, 4], [4, 76, 2], [6, 79, 2], [8, 81, 4]];
  final a = <Bar>[
    [[0, 74, 2], [3, 77, 1], [4, 74, 1], [6, 79, 2], [10, 77, 1], [11, 74, 1], [12, 72, 2], [14, 74, 2]],
    [[2, 69, 2], [4, 72, 2], [7, 74, 3]],
    [[0, 74, 2], [3, 77, 1], [4, 74, 1], [6, 79, 2], [10, 81, 1], [11, 79, 1], [12, 77, 2], [14, 79, 2]],
    [[2, 83, 2], [4, 81, 2], [6, 79, 4], [12, 77, 2], [14, 74, 2]],
    [[0, 77, 3], [3, 74, 1], [4, 77, 2], [6, 81, 2], [8, 79, 4], [12, 77, 2], [14, 74, 2]],
    [[0, 76, 3], [3, 72, 1], [4, 76, 2], [6, 79, 2], [8, 84, 4], [12, 81, 2], [14, 79, 2]],
    [[0, 81, 2], [2, 79, 1], [3, 77, 1], [4, 74, 4], [10, 72, 2], [12, 74, 4]],
    fillA,
  ];
  final b = <Bar>[
    [[0, 81, 1], [2, 81, 1], [3, 79, 1], [5, 77, 1], [6, 74, 2], [10, 77, 2], [12, 79, 2], [14, 81, 2]],
    [[0, 84, 3], [3, 81, 1], [4, 79, 2], [6, 77, 2], [8, 74, 6]],
    [[0, 83, 1], [2, 83, 1], [3, 81, 1], [5, 79, 1], [6, 74, 2], [10, 79, 2], [12, 81, 2], [14, 83, 2]],
    [[0, 86, 3], [3, 83, 1], [4, 81, 2], [6, 79, 2], [8, 74, 6]],
    [[0, 82, 2], [2, 81, 2], [4, 77, 4], [8, 74, 2], [10, 77, 2], [12, 81, 4]],
    [[0, 84, 2], [2, 81, 2], [4, 79, 4], [8, 76, 2], [10, 79, 2], [12, 84, 4]],
    [[0, 86, 3], [3, 84, 1], [4, 81, 2], [6, 77, 2], [8, 81, 2], [10, 79, 2], [12, 77, 2], [14, 74, 2]],
    [[0, 76, 2], [2, 79, 2], [4, 81, 4]],
  ];
  // B counter line: two off-beat half notes per bar
  final counter = [(65, 69), (72, 69), (71, 67), (74, 71), (70, 65), (67, 64), (65, 62), (64, 61)];
  for (var bar = 0; bar < bars; bar++) {
    final c = chords[bar % 8], t0 = bar * 16 * st, inB = bar >= 8, fill = bar % 8 == 7;
    final tones = triad(c);
    // syncopated bass: root, octave pops, b7 and fifth
    for (final (s, o, l) in [(0, 0, 3), (3, 0, 1), (6, 12, 1), (7, 0, 2), (10, 10, 1), (11, 12, 1), (14, 7, 2)]) {
      final m = c.$1 - 12 + o;
      tone(rest, t0 + s * st, l * st * .8, f: mtof(m), w: W.sq, vol: .1, d: .1, s: .4, r: .03, lp: 800, wrap: true);
      tone(rest, t0 + s * st, l * st * .8, f: mtof(m), w: W.tri, vol: .16, r: .03, wrap: true);
    }
    // muted chord stabs on the off-beats
    for (final s in [2, 6, 11]) {
      for (final m in tones) {
        tone(rest, t0 + s * st, st * .5, f: mtof(m + 12), w: W.sq, duty: .25, vol: .03, d: .04, s: .2, r: .03, lp: 2200, wrap: true);
      }
    }
    // drums: kick, claps on 2 and 4, 16th hats with 8th accents
    for (final s in [0, 7, 10]) {
      kick(rest, t0 + s * st, .45, wrap: true);
    }
    clap(rest, t0 + 4 * st, .16, wrap: true);
    if (fill) {
      roll(rest, t0 + 12 * st, 2, st, .12, .16, wrap: true);
      tom(rest, t0 + 14 * st, 196, .3, wrap: true);
      tom(rest, t0 + 15 * st, 131, .32, wrap: true);
    } else {
      clap(rest, t0 + 12 * st, .16, wrap: true);
    }
    for (var s = 0; s < (fill ? 12 : 16); s++) {
      hat(rest, t0 + s * st, s.isEven ? .045 : .022, wrap: true, len: s == 14 ? .09 : .025);
    }
    // lead
    playBar(lead, (inB ? b : a)[bar % 8], t0, st, w: W.sq, vol: .085, a: .006, d: .15, s: .6, r: .06, vib: .004, lp: 3800);
    if (inB) {
      final (x, y) = counter[bar % 8];
      playBar(lead, [[2, x, 6], [10, y, 6]], t0, st, w: W.tri, vol: .09, a: .03, r: .1, vib: .006);
    }
  }
  finish('maths', rest, lead, st * 3, .25, .4, 1.05);
}

// english: 120 BPM, F major, bouncy swung 8ths, whistle lead with vibrato and scoops.
void english() {
  const bpm = 120.0, bars = 16, st = 60 / bpm / 4, swing = .35;
  final rest = buf(bars * 16 * st), lead = buf(bars * 16 * st);
  const f = (53, false), cc = (48, false), dm = (50, true), bb = (46, false), am = (45, true);
  final chords = <Chord>[f, cc, dm, bb, f, cc, bb, cc, bb, cc, am, dm, bb, cc, f, cc];
  final a = <Bar>[
    [[0, 72, 2], [2, 77, 2], [4, 77, 2], [6, 79, 2], [8, 81, 4], [12, 77, 4]],
    [[0, 79, 3], [4, 76, 2], [6, 72, 2], [8, 74, 2], [10, 76, 2], [12, 79, 4]],
    [[0, 81, 2], [2, 77, 2], [4, 81, 2], [6, 84, 2], [8, 86, 6, 81], [14, 84, 2]],
    [[0, 82, 4], [4, 81, 2], [6, 79, 2], [8, 77, 8]],
    [[0, 72, 2], [2, 77, 2], [4, 77, 2], [6, 79, 2], [8, 81, 4], [12, 77, 4]],
    [[0, 79, 2], [2, 76, 2], [4, 79, 2], [6, 84, 2], [8, 82, 4], [12, 79, 4]],
    [[0, 81, 2], [2, 79, 2], [4, 77, 2], [6, 74, 2], [8, 77, 4], [12, 74, 2], [14, 72, 2]],
    [[0, 76, 4], [4, 79, 6]],
  ];
  final b = <Bar>[
    [[0, 86, 4, 82], [4, 84, 2], [6, 82, 2], [8, 81, 4], [12, 77, 4]],
    [[0, 84, 4], [4, 82, 2], [6, 81, 2], [8, 79, 8]],
    [[0, 81, 2], [2, 84, 2], [4, 88, 4], [8, 86, 2], [10, 84, 2], [12, 81, 4]],
    [[0, 86, 6], [6, 84, 2], [8, 81, 4], [12, 77, 4]],
    [[0, 82, 2], [2, 81, 2], [4, 82, 2], [6, 86, 2], [8, 89, 4, 86], [12, 86, 4]],
    [[0, 84, 2], [2, 82, 2], [4, 79, 2], [6, 76, 2], [8, 79, 8]],
    [[0, 77, 2], [2, 81, 2], [4, 84, 4], [8, 88, 6, 84], [14, 86, 2]],
    [[0, 84, 4], [4, 79, 6]],
  ];
  // B counter-melody: mallet-like quarter notes
  final counter = <Bar>[
    [[0, 62, 4], [4, 65, 4], [8, 70, 4], [12, 69, 4]],
    [[0, 67, 4], [4, 64, 4], [8, 60, 4], [12, 64, 4]],
    [[0, 64, 4], [4, 69, 4], [8, 72, 4], [12, 71, 4]],
    [[0, 69, 4], [4, 65, 4], [8, 62, 4], [12, 64, 4]],
    [[0, 65, 4], [4, 70, 4], [8, 74, 4], [12, 72, 4]],
    [[0, 70, 4], [4, 67, 4], [8, 64, 4], [12, 67, 4]],
    [[0, 69, 4], [4, 72, 4], [8, 77, 4], [12, 76, 4]],
    [[0, 72, 4], [4, 67, 4], [8, 64, 8]],
  ];
  for (var bar = 0; bar < bars; bar++) {
    final c = chords[bar], t0 = bar * 16 * st, inB = bar >= 8, fill = bar % 8 == 7;
    final tones = triad(c);
    // oom-pah bass: root, fifth, octave, fifth
    for (final (s, o) in [(0, 0), (4, 7), (8, 12), (12, 7)]) {
      tone(rest, t0 + s * st, st * 2.5, f: mtof(c.$1 - 12 + o), w: W.tri, vol: .28, d: .15, s: .4, r: .04, wrap: true);
    }
    // swung off-beat chord chunks
    for (final s in [2, 6, 10, 14]) {
      for (final m in tones) {
        tone(rest, t0 + at(s, st, swing), st, f: mtof(m + 12), w: W.sq, vol: .028, d: .06, s: .3, r: .04, lp: 2000, wrap: true);
      }
    }
    // drums
    kick(rest, t0, .42, wrap: true);
    kick(rest, t0 + 8 * st, .38, wrap: true);
    snare(rest, t0 + 4 * st, .13, wrap: true);
    if (fill) {
      for (final s in [10, 12, 13, 14, 15]) {
        snare(rest, t0 + s * st, .07 + .02 * (s - 10), wrap: true);
      }
    } else {
      snare(rest, t0 + 12 * st, .13, wrap: true);
    }
    for (var s = 2; s < 16; s += 4) {
      hat(rest, t0 + at(s, st, swing), .05, wrap: true);
    }
    // whistle lead
    playBar(lead, (inB ? b : a)[bar % 8], t0, st,
        w: W.sine, vol: .13, a: .02, d: .4, s: .7, r: .08, vib: .012, vibRate: 5.5, swing: swing);
    if (inB) {
      playBar(lead, counter[bar % 8], t0, st, w: W.sq, vol: .045, a: .003, d: .08, s: .2, r: .06, lp: 2200, gate: .5, swing: swing);
    }
  }
  finish('english', rest, lead, st * 3, .25, .4, 1.02);
}

// science: 90 BPM, E minor, spacey: echoing 16th arps, slow pad, gliding sine lead.
// Bars 12-13 are a breakdown (no kick or snare).
void science() {
  const bpm = 90.0, bars = 16, st = 60 / bpm / 4;
  final rest = buf(bars * 16 * st), space = buf(bars * 16 * st);
  const em = (52, true), c = (48, false), g = (55, false), d = (50, false), am = (57, true), b7 = (47, false), bm = (47, true);
  final chords = <Chord>[em, c, g, d, em, c, am, b7, c, d, bm, em, am, c, d, b7];
  final a = <Bar>[
    [[0, 71, 6], [6, 74, 2], [8, 76, 8]],
    [[0, 79, 4, 76], [4, 76, 4], [8, 72, 8]],
    [[0, 74, 6], [6, 71, 2], [8, 74, 4], [12, 78, 4]],
    [[0, 76, 12], [12, 74, 4]],
    [[0, 71, 6], [6, 74, 2], [8, 76, 6], [14, 79, 2]],
    [[0, 83, 8, 79], [8, 79, 4], [12, 76, 4]],
    [[0, 81, 6], [6, 79, 2], [8, 76, 4], [12, 72, 4]],
    [[0, 75, 6], [6, 78, 6]],
  ];
  final b = <Bar>[
    [[0, 79, 4], [4, 84, 8, 79], [12, 83, 4]],
    [[0, 81, 8], [8, 78, 4], [12, 74, 4]],
    [[0, 78, 4], [4, 83, 8], [12, 81, 4]],
    [[0, 79, 12], [12, 76, 4]],
    [[0, 76, 4], [4, 81, 12, 76]],
    [[0, 79, 8], [8, 76, 8]],
    [[0, 78, 4], [4, 81, 4], [8, 86, 8, 81]],
    [[0, 87, 6, 83], [6, 83, 6]],
  ];
  final counter = [(64, 67), (66, 69), (66, 62), (64, 67), (64, 60), (64, 67), (66, 69), (66, 63)];
  for (var bar = 0; bar < bars; bar++) {
    final ch = chords[bar], t0 = bar * 16 * st, inB = bar >= 8, fill = bar % 8 == 7;
    final breakdown = bar == 12 || bar == 13;
    final tones = triad(ch);
    // slow pad, a little brighter in B
    for (final m in tones) {
      for (final det in [-.002, .002]) {
        tone(rest, t0, 16 * st - .1, f: mtof(m + 12) * (1 + det), w: W.sq, vol: .022, a: .7, r: .8, lp: inB ? 1100 : 750, wrap: true);
      }
    }
    // deep bass
    for (final (s, l) in [(0, 8), (10, 6)]) {
      tone(rest, t0 + s * st, l * st * .9, f: mtof(ch.$1 - 12), w: W.tri, vol: .26, a: .02, d: .4, s: .6, r: .1, wrap: true);
    }
    // 16th arp, up and down, into the echo bus
    final up = [tones[0] + 12, tones[1] + 12, tones[2] + 12, tones[0] + 24, tones[1] + 24];
    for (var s = 0; s < 16; s++) {
      final m = up[[0, 1, 2, 3, 4, 3, 2, 1][s % 8]];
      tone(space, t0 + s * st, st * .8, f: mtof(m), w: W.sq, duty: .125, vol: .032, d: .06, s: .15, r: .04, lp: 2600, wrap: true);
    }
    // half-time drums
    if (!breakdown) {
      kick(rest, t0, .42, wrap: true);
      kick(rest, t0 + 10 * st, .3, wrap: true);
      clap(rest, t0 + 8 * st, .11, wrap: true);
    }
    for (var s = 2; s < 16; s += 4) {
      hat(rest, t0 + s * st, .03, wrap: true);
    }
    if (fill) {
      for (final (s, fr) in [(12, 220.0), (13, 185.0), (14, 147.0), (15, 110.0)]) {
        tom(rest, t0 + s * st, fr, .26, wrap: true);
      }
    }
    // theremin-ish lead
    playBar(space, (inB ? b : a)[bar % 8], t0, st, w: W.sine, vol: .12, a: .05, r: .15, vib: .01, vibRate: 4.5, gate: .95);
    if (inB) {
      final (x, y) = counter[bar % 8];
      playBar(space, [[0, x, 8], [8, y, 8]], t0, st, w: W.tri, vol: .07, a: .08, r: .2, vib: .005);
    }
  }
  finish('science', rest, space, st * 3, .42, .55, .9);
}

// gk: 104 BPM, G major adventure march: brass lead, fife counter, snare rolls and toms.
void gk() {
  const bpm = 104.0, bars = 16, st = 60 / bpm / 4;
  final rest = buf(bars * 16 * st), lead = buf(bars * 16 * st);
  const g = (55, false), c = (48, false), d = (50, false), em = (52, true), am = (45, true);
  final chords = <Chord>[g, c, g, d, em, c, d, g, c, g, am, d, c, g, d, d];
  final a = <Bar>[
    [[0, 67, 3], [3, 67, 1], [4, 71, 4], [8, 74, 6], [14, 74, 2]],
    [[0, 76, 3], [3, 74, 1], [4, 72, 4], [8, 76, 8]],
    [[0, 74, 3], [3, 71, 1], [4, 67, 4], [8, 71, 3], [11, 74, 1], [12, 79, 4]],
    [[0, 78, 4], [4, 76, 4], [8, 74, 8]],
    [[0, 71, 3], [3, 71, 1], [4, 76, 4], [8, 79, 6], [14, 79, 2]],
    [[0, 81, 3], [3, 79, 1], [4, 76, 4], [8, 72, 3], [11, 76, 1], [12, 79, 4]],
    [[0, 78, 3], [3, 76, 1], [4, 74, 4], [8, 78, 4], [12, 81, 4]],
    [[0, 79, 8]],
  ];
  final b = <Bar>[
    [[0, 84, 6], [6, 83, 2], [8, 81, 4], [12, 79, 4]],
    [[0, 83, 6], [6, 81, 2], [8, 79, 8]],
    [[0, 81, 3], [3, 79, 1], [4, 76, 4], [8, 84, 6], [14, 83, 2]],
    [[0, 81, 12], [12, 78, 4]],
    [[0, 79, 3], [3, 81, 1], [4, 84, 4], [8, 88, 6], [14, 86, 2]],
    [[0, 86, 3], [3, 83, 1], [4, 79, 4], [8, 83, 4], [12, 86, 4]],
    [[0, 86, 3], [3, 84, 1], [4, 81, 4], [8, 78, 4], [12, 74, 4]],
    [[0, 78, 4], [4, 81, 4]],
  ];
  final fife = <Bar>[
    [[0, 64, 4], [4, 67, 4], [8, 72, 4], [12, 67, 4]],
    [[0, 71, 4], [4, 67, 4], [8, 62, 4], [12, 67, 4]],
    [[0, 69, 4], [4, 72, 4], [8, 76, 4], [12, 72, 4]],
    [[0, 66, 4], [4, 69, 4], [8, 74, 4], [12, 69, 4]],
    [[0, 72, 4], [4, 76, 4], [8, 79, 4], [12, 76, 4]],
    [[0, 74, 4], [4, 71, 4], [8, 67, 4], [12, 71, 4]],
    [[0, 69, 4], [4, 66, 4], [8, 62, 4], [12, 66, 4]],
    [[0, 66, 4], [4, 69, 4]],
  ];
  for (var bar = 0; bar < bars; bar++) {
    final ch = chords[bar], t0 = bar * 16 * st, inB = bar >= 8, fill = bar % 8 == 7;
    final tones = triad(ch);
    // tuba bass: root and fifth below on the beats
    for (final (s, o) in [(0, 0), (4, -5), (8, 0), (12, -5)]) {
      final m = ch.$1 - 12 + o;
      tone(rest, t0 + s * st, st * 2.4, f: mtof(m), w: W.sq, vol: .1, d: .12, s: .5, r: .04, lp: 700, wrap: true);
      tone(rest, t0 + s * st, st * 2.4, f: mtof(m), w: W.tri, vol: .16, r: .04, wrap: true);
    }
    // horn chords on the off-beats
    for (final s in [2, 6, 10, 14]) {
      for (final m in tones) {
        tone(rest, t0 + s * st, st * 1.2, f: mtof(m + 12), w: W.sq, vol: .025, a: .01, d: .08, s: .4, r: .05, lp: 1800, wrap: true);
      }
    }
    // march drums: kick on 1 and 3, snare on 2 and 4 with a roll every 4 bars
    kick(rest, t0, .42, wrap: true);
    kick(rest, t0 + 8 * st, .38, wrap: true);
    snare(rest, t0 + 4 * st, .14, wrap: true);
    if (fill) {
      roll(rest, t0 + 8 * st, 8, st / 2, .05, .14, wrap: true);
      for (final (s, fr) in [(12, 196.0), (13, 196.0), (14, 147.0), (15, 110.0)]) {
        tom(rest, t0 + s * st, fr, .3, wrap: true);
      }
    } else if (bar % 4 == 3) {
      roll(rest, t0 + 12 * st, 8, st / 2, .04, .13, wrap: true);
    } else {
      snare(rest, t0 + 12 * st, .14, wrap: true);
      snare(rest, t0 + 14 * st, .06, wrap: true);
      snare(rest, t0 + 15 * st, .07, wrap: true);
    }
    for (var s = 2; s < 16; s += 4) {
      hat(rest, t0 + s * st, .03, wrap: true);
    }
    // brass lead (square + triangle an octave down), fife counter-melody in B
    final mel = (inB ? b : a)[bar % 8];
    playBar(lead, mel, t0, st, w: W.sq, duty: .3, vol: .08, a: .012, d: .25, s: .6, r: .07, vib: .004, lp: 3400);
    playBar(lead, mel, t0, st, w: W.tri, vol: .07, a: .012, r: .07, transpose: -12);
    if (inB) {
      playBar(lead, fife[bar % 8], t0, st, w: W.sine, vol: .07, a: .01, d: .1, s: .5, r: .05, vib: .008, vibRate: 6, gate: .7, transpose: 12);
    }
  }
  finish('gk', rest, lead, st * 3, .22, .35, 1.1);
}

// results: 128 BPM, C major, triumphant 8-bar fanfare loop (A = bars 0-3, B = 4-7).
void results() {
  const bpm = 128.0, bars = 8, st = 60 / bpm / 4;
  final rest = buf(bars * 16 * st), lead = buf(bars * 16 * st);
  const c = (48, false), f = (53, false), g = (55, false), am = (57, true);
  final chords = <Chord>[c, f, g, c, am, f, g, c];
  final mel = <Bar>[
    [[0, 72, 2], [2, 76, 2], [4, 79, 4], [8, 84, 6], [14, 83, 2]],
    [[0, 81, 4], [4, 77, 2], [6, 81, 2], [8, 84, 8]],
    [[0, 86, 4], [4, 83, 2], [6, 79, 2], [8, 83, 4], [12, 86, 4]],
    [[0, 84, 12], [12, 79, 4]],
    [[0, 81, 2], [2, 84, 2], [4, 88, 4], [8, 86, 4], [12, 84, 4]],
    [[0, 81, 2], [2, 84, 2], [4, 89, 4], [8, 88, 4], [12, 86, 4]],
    [[0, 86, 3], [3, 84, 1], [4, 83, 4], [8, 79, 4], [12, 83, 4]],
    [[0, 84, 8]],
  ];
  final counter = [(72, 76), (72, 77), (74, 71), (72, 76)];
  for (var bar = 0; bar < bars; bar++) {
    final ch = chords[bar], t0 = bar * 16 * st, inB = bar >= 4, fill = bar == 7;
    final tones = triad(ch);
    for (final m in tones) {
      tone(rest, t0, 16 * st - .05, f: mtof(m + 12), w: W.sq, vol: .03, a: .1, r: .25, lp: 1200, wrap: true);
    }
    // driving octave bass
    for (var s = 0; s < 16; s += 2) {
      final m = ch.$1 - 12 + ((s ~/ 2).isOdd ? 12 : 0);
      tone(rest, t0 + s * st, st * 1.7, f: mtof(m), w: W.sq, vol: .11, d: .12, s: .5, r: .03, lp: 950, wrap: true);
      tone(rest, t0 + s * st, st * 1.7, f: mtof(m), w: W.tri, vol: .13, r: .03, wrap: true);
    }
    for (var s = 0; s < 16; s += 4) {
      kick(rest, t0 + s * st, .45, wrap: true);
    }
    snare(rest, t0 + 4 * st, .17, wrap: true);
    if (fill) {
      roll(rest, t0 + 10 * st, 2, st, .1, .13, wrap: true);
      for (final (s, fr) in [(12, 220.0), (13, 175.0), (14, 147.0), (15, 110.0)]) {
        tom(rest, t0 + s * st, fr, .3, wrap: true);
      }
    } else {
      snare(rest, t0 + 12 * st, .17, wrap: true);
    }
    for (var s = 2; s < 16; s += 4) {
      hat(rest, t0 + s * st, .05, wrap: true, len: .05);
    }
    // fanfare lead doubled an octave down; B adds a harmony counter line
    playBar(lead, mel[bar], t0, st, w: W.sq, vol: .085, a: .006, d: .25, s: .6, r: .07, vib: .005, lp: 4200);
    playBar(lead, mel[bar], t0, st, w: W.tri, vol: .07, r: .07, transpose: -12);
    if (inB) {
      final (x, y) = counter[bar - 4];
      playBar(lead, [[0, x, 8], [8, y, 8]], t0, st, w: W.tri, vol: .08, a: .03, r: .1, vib: .006);
    }
  }
  finish('results', rest, lead, st * 3, .25, .4, .9);
}

// ---------------------------------------------------------------- checks + web copies

/// Halves the sample rate (44.1 -> 22.05 kHz) through a windowed-sinc low-pass.
/// [loop] filters circularly so a music loop's seam stays clean.
Float64List halfRate(Float64List x, bool loop) {
  const taps = 31, fc = .22; // cutoff as a fraction of the input rate (~9.7 kHz)
  final h = List<double>.generate(taps, (i) {
    final k = i - taps ~/ 2;
    final sinc = k == 0 ? 2 * fc : sin(2 * pi * fc * k) / (pi * k);
    return sinc * (.54 - .46 * cos(2 * pi * i / (taps - 1)));
  });
  final norm = h.reduce((p, q) => p + q);
  final out = Float64List(x.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    var acc = 0.0;
    for (var j = 0; j < taps; j++) {
      var k = 2 * i + j - taps ~/ 2;
      if (loop) {
        k %= x.length;
      } else if (k < 0 || k >= x.length) {
        continue;
      }
      acc += h[j] * x[k];
    }
    out[i] = acc / norm;
  }
  return out;
}

/// Prints peak, RMS and (for loops) the seam delta |x[0] - x[last]| next to the
/// largest step anywhere in the file. Returns false if peak > 0.8 or silent.
bool report(String path, Float64List y, bool loop) {
  var peak = 0.0, sum = 0.0, step = 0.0;
  for (var i = 0; i < y.length; i++) {
    peak = max(peak, y[i].abs());
    sum += y[i] * y[i];
    if (i > 0) step = max(step, (y[i] - y[i - 1]).abs());
  }
  final rms = sqrt(sum / y.length);
  final ok = peak <= .8 && rms > .005;
  final seam = loop ? '  seam ${(y.first - y.last).abs().toStringAsFixed(4)} (max step ${step.toStringAsFixed(4)})' : '';
  stdout.writeln('${ok ? '  ' : '!!'} $path  peak ${peak.toStringAsFixed(3)}  rms ${rms.toStringAsFixed(4)}$seam');
  return ok;
}

void main(List<String> args) {
  final wi = args.indexOf('--web');
  if (wi >= 0 && wi + 1 >= args.length) {
    stderr.writeln('usage: dart run tool/gen_sounds.dart [--web <dir>]');
    exit(64);
  }
  final web = wi >= 0 ? args[wi + 1] : null;

  sfx();
  home();
  game();
  maths();
  english();
  science();
  gk();
  results();

  var ok = true;
  written.forEach((path, y) {
    final loop = path.contains('/music/');
    ok &= report(path, y, loop);
    if (web != null) {
      final out = '$web/${path.substring('assets/'.length)}';
      final w = halfRate(y, loop);
      writePcm(out, w, sr ~/ 2);
      ok &= report(out, w, loop);
    }
  });
  if (!ok) {
    stderr.writeln('some files are too loud (peak > 0.8) or silent');
    exit(1);
  }
}
