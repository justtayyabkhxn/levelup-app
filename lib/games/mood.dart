import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final moodIcon = Sprite.art([
  [
    '................', '..oooooooooooo..', '..o..........o..', '..o..........o..',
    '..o..oo..oo..o..', '..o..oo..oo..o..', '..o..........o..', '..o..........o..',
    '..o.o......o.o..', '..o..oooooo..o..', '..o..........o..', '..oooooooooooo..',
    '................', '...ww..ww..bb...', '...ww..ww..bb...', '................',
  ],
  [
    '................', '..oooooooooooo..', '..o..........o..', '..o..........o..',
    '..o......oo..o..', '..o.ooo..oo..o..', '..o..........o..', '..o..........o..',
    '..o.oooooooo.o..', '..o..oooooo..o..', '..o..........o..', '..oooooooooooo..',
    '................', '...ww..bb..ww...', '...ww..bb..ww...', '................',
  ],
  [
    '................', '..oooooooooooo..', '..o..........o..', '..o..oo..oo..o..',
    '..o..oo..oo..o..', '..o..oo..oo..o..', '..o..........o..', '..o....oo....o..',
    '..o...o..o...o..', '..o....oo....o..', '..o..........o..', '..oooooooooooo..',
    '................', '...bb..ww..ww...', '...bb..ww..ww...', '................',
  ],
]);

/// Sprite at [size] cells wide, mosaicked by block [b] (pixelate build-in).
void _pix(Px p, Sprite s, double cx, double cy, double size, int b, {Color? tint}) {
  if (size <= 0) return;
  final sp = b <= 1 ? s : Sprite(s.w, s.h, [mosaic(s, 0, b)]);
  p.spriteC(sp, cx, cy, scale: size / s.w, tint: tint);
}

int _block(double lt) => lt < .07 ? 4 : lt < .14 ? 2 : 1;

/// Find the face on the wall that matches the target mood before time runs out.
class MoodGame extends GameWidget {
  const MoodGame(super.ctl, {super.key});
  @override
  State<MoodGame> createState() => _MoodState();
}

class _MoodState extends LoopState<MoodGame> {
  static const cols = 48, outDur = .32, wallTop = 25.0;
  double rows = 0, ox = 4, oy = wallTop, cs = 10;
  int round = 0, combo = 0, target = 0, answer = 0, gw = 3, gh = 3;
  List<int> wall = [];
  List<double> frown = [];
  List<Spring> pop = [], wob = [];
  final tpop = Spring(0, k: 380, d: 22); // target face
  final squash = Spring(1, k: 520, d: 20); // mascot
  double limit = 6, left = 6, bar = 1, t = 0, out = -1, react = 0;
  bool good = false;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP THE MATCHING FACE');
    newRound();
  }

  int other(int v) => (v + 1 + rng.nextInt(5)) % 6;
  double delay(int i) => .08 + (i % gw + i ~/ gw) * .05;

  void newRound() {
    gw = round < 4 ? 3 : 4;
    gh = round < 4 ? 3 : round < 10 ? 4 : 5;
    if (round == 4) ctl.hint('MORE FACES');
    if (round == 6) ctl.hint('ONE DETAIL DIFFERS');
    target = rng.nextInt(36);
    final te = target ~/ 6, tm = target % 6, n = gw * gh;
    answer = rng.nextInt(n);
    wall = List.generate(n, (i) {
      if (i == answer) return target;
      // later rounds: decoys differ by exactly one feature
      if (round >= 6 || (round >= 3 && rng.nextBool())) {
        return rng.nextBool() ? te * 6 + other(tm) : other(te) * 6 + tm;
      }
      var f = target;
      while (f == target) {
        f = rng.nextInt(36);
      }
      return f;
    });
    frown = List.filled(n, 0);
    pop = List.generate(n, (_) => Spring(0, k: 380, d: 20));
    wob = List.generate(n, (_) => Spring(0, k: 700, d: 9));
    tpop
      ..x = 0
      ..v = 0
      ..target = 1;
    limit = max(2.4, 6.5 - round * .22);
    left = limit;
    t = 0;
    out = -1;
  }

  @override
  void update(double dt) {
    t += dt;
    react = max(0, react - dt);
    for (var i = 0; i < wall.length; i++) {
      frown[i] = max(0, frown[i] - dt);
      if (out < 0 && t > delay(i)) pop[i].target = 1;
      pop[i].step(dt);
      wob[i].step(dt);
    }
    tpop.step(dt);
    squash.step(dt);
    bar = approach(bar, left / limit, 14, dt);
    if (out >= 0) {
      out += dt;
      if (out > outDur) {
        round++;
        newRound();
      }
      return;
    }
    if (t > .35) left -= dt; // grace while the wall builds
    if (left <= 0) {
      left = 0;
      ctl.end();
    }
  }

  void down(Offset c) {
    if (ctl.over || out >= 0 || rows == 0) return;
    final gx = ((c.dx - ox) / cs).floor(), gy = ((c.dy - oy) / cs).floor();
    if (gx < 0 || gy < 0 || gx >= gw || gy >= gh) return;
    final i = gy * gw + gx;
    final at = Offset(ox + (gx + .5) * cs, oy + (gy + .5) * cs);
    if (i == answer) {
      final fast = limit - left < limit * .4;
      combo = fast ? combo + 1 : 0;
      final pts = 1 + (combo >= 2 ? combo - 1 : 0);
      ctl.add(pts, at: at, color: combo >= 2 ? C.blue : C.orange);
      if (combo >= 2) {
        ctl.popText(at - const Offset(0, 5), 'COMBO x$combo', C.blue);
      } else if (fast) {
        ctl.popText(at - const Offset(0, 5), 'FAST', C.blue);
      }
      ctl.bump();
      pop[i].kick(9);
      for (var j = 0; j < wall.length; j++) {
        if (j != i) pop[j].target = 0;
      }
      squash.x = 1.3;
      react = .6;
      good = true;
      out = 0;
    } else {
      frown[i] = .7;
      wob[i].kick(40);
      left = max(0, left - 1.2);
      combo = 0;
      ctl.hit();
      ctl.popText(at, '-1s', C.white);
      squash.x = .75;
      react = .5;
      good = false;
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: down,
        paint: (p) {
          rows = p.rows;
          // time bar
          p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
          final blink = bar < .3 && (time * 6).floor().isEven;
          p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
          p.text('ROUND ${round + 1}', 4, 3.4, size: 1.4, color: C.white.withValues(alpha: .7));
          if (combo >= 2) p.text('COMBO x$combo', 38, 3.4, size: 1.4, color: C.blue, center: true);

          // target card
          final tk = tpop.x;
          final bc = combo >= 2 ? C.blue : C.orange;
          p.box(24 - 7 * tk, 13 - 7 * tk, 14 * tk, 14 * tk, bc, .5);
          _pix(p, faceAt(target), 24, 13, 10 * tk, _block(t));
          if (tk > .6) {
            p.text('${eyes[target ~/ 6].toUpperCase()} + ${mouths[target % 6].toUpperCase()}', 24, 21,
                size: 1.6, center: true);
          }

          // mascot
          final mascot = ctl.over
              ? face('shut', 'o')
              : react > 0
                  ? (good ? face('up', 'grin') : face('wide', 'frown'))
                  : bar < .3
                      ? face('side', 'o')
                      : ctl.player;
          final sq = squash.x;
          p.spriteFoot(mascot, 8, 16, scale: 6 / 9, sx: 1 / sq, sy: sq);

          // wall
          final avail = rows - wallTop - 2;
          cs = min(40 / gw, avail / gh);
          ox = (cols - cs * gw) / 2;
          oy = wallTop + max(0.0, (avail - cs * gh) / 3);
          final fs = cs * .62;
          for (var i = 0; i < wall.length; i++) {
            final gx = i % gw, gy = i ~/ gw;
            final cx = ox + (gx + .5) * cs + wob[i].x * .5, cy = oy + (gy + .5) * cs;
            final k = pop[i].x;
            if (k <= .02) continue;
            final f = wall[i];
            final s = frown[i] > 0 ? face(eyes[f ~/ 6], 'frown') : faceAt(f);
            if (out >= 0 && i == answer) {
              final h = cs * .86 * k;
              p.rect(cx - h / 2, cy - h / 2, h, h, C.blue);
              _pix(p, s, cx, cy, fs * k, 1, tint: C.white);
              continue;
            }
            if (ctl.over && i == answer && (time * 4).floor().isEven) {
              p.box(cx - cs * .45, cy - cs * .45, cs * .9, cs * .9, C.white, .4);
            }
            if (frown[i] > 0) p.box(cx - cs * .45, cy - cs * .45, cs * .9, cs * .9, C.white, .3);
            _pix(p, s, cx, cy, fs * k, out >= 0 ? (out < .1 ? 2 : 4) : _block(t - delay(i)));
          }
        },
      );
}
