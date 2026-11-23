import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

/// 3x3 grid of 4x4 rings; the odd cell [o] has a notch and a coloured core.
String _oddPx(int x, int y, (int, int, String) o) {
  final lx = x % 6, ly = y % 6;
  if (lx > 3 || ly > 3) return '.';
  final ring = lx == 0 || lx == 3 || ly == 0 || ly == 3;
  if (x ~/ 6 == o.$1 && y ~/ 6 == o.$2) return ring ? (lx == 3 && ly == 0 ? '.' : 'o') : o.$3;
  return ring ? 'o' : '.';
}

final oddIcon = Sprite.art([
  for (final o in [(2, 0, 'b'), (0, 2, 'w'), (1, 1, 'b')])
    [
      for (var y = 0; y < 16; y++) [for (var x = 0; x < 16; x++) _oddPx(x, y, o)].join()
    ]
]);

final _bases = [
  ['.oo.oo.', 'ooooooo', 'ooooooo', 'ooooooo', '.ooooo.', '..ooo..', '...o...'], // heart
  ['.ooooo.', 'o.....o', 'o.o.o.o', 'o.....o', 'o.ooo.o', 'o.....o', '.ooooo.'], // smiley
  ['...o...', '..ooo..', '.ooooo.', 'ooooooo', '.o...o.', '.o.o.o.', '.ooooo.'], // house
  ['...o...', '..ooo..', '.ooooo.', '..ooo..', '.ooooo.', 'ooooooo', '...o...'], // tree
  ['o.....o', 'oo...oo', 'ooooooo', 'o.o.o.o', 'ooooooo', 'oo.o.oo', '.ooooo.'], // cat
  ['..ooo..', '.ooooo.', 'oo.o.oo', 'ooooooo', 'ooooooo', 'ooooooo', 'o.o.o.o'], // ghost
  ['..ooo..', '.oo.oo.', 'ooooooo', 'o.ooo.o', '..o.o..', '..o.o..', '..ooo..'], // mushroom
  ['.o...o.', '..o.o..', '.ooooo.', 'oo.o.oo', 'ooooooo', 'o.o.o.o', '.o...o.'], // invader
].map(Sprite.rows).toList();

/// One sprite in the grid differs by a pixel or a few. Tap it.
class OddGame extends GameWidget {
  const OddGame(super.ctl, {super.key});
  @override
  State<OddGame> createState() => _OddState();
}

class _OddState extends LoopState<OddGame> {
  static const cols = 48, outDur = .35, gridTop = 16.0;
  double rows = 0, ox = 4, oy = gridTop, cs = 8;
  int round = 0, n = 3, odd = 0, combo = 0;
  Sprite base = _bases[0], oddS = _bases[0];
  double limit = 8, left = 8, bar = 1, t = 0, out = -1, react = 0;
  List<double> miss = [];
  List<Spring> pop = [], wob = [];
  final squash = Spring(1, k: 520, d: 20);
  bool good = false;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP THE ODD ONE OUT');
    newRound();
  }

  double delay(int i) => .06 + (i % n + i ~/ n) * .035;

  void newRound() {
    if (round == 3) ctl.hint('NO MORE BLUE CLUES');
    if (round == 7) ctl.hint('SMALLER DIFFERENCES');
    if (round == 12) ctl.hint('ONE PIXEL ONLY');
    n = min(6, 3 + round ~/ 3);
    final ink = round >= 5 && rng.nextBool() ? C.white : C.orange;
    final src = _bases[rng.nextInt(_bases.length)];
    base = src.tint(ink);
    final m = {for (final q in src.frames[0]) (q.$1, q.$2): ink};
    final touched = <(int, int)>{};
    // early: one pixel turns blue; then 3, 2, finally 1 orange pixel added/removed
    final changes = round < 3 ? 1 : round < 7 ? 3 : round < 12 ? 2 : 1;
    for (var k = 0; k < changes; k++) {
      final filled = m.keys.where((q) => !touched.contains(q)).toList();
      if (round < 3) {
        m[filled[rng.nextInt(filled.length)]] = C.blue;
      } else if (rng.nextBool()) {
        final q = filled[rng.nextInt(filled.length)];
        m.remove(q);
        touched.add(q);
      } else {
        final empty = [
          for (var y = 0; y < 7; y++)
            for (var x = 0; x < 7; x++)
              if (!m.containsKey((x, y)) &&
                  !touched.contains((x, y)) &&
                  [(1, 0), (-1, 0), (0, 1), (0, -1)].any((d) => m.containsKey((x + d.$1, y + d.$2))))
                (x, y)
        ];
        final q = empty[rng.nextInt(empty.length)];
        m[q] = ink;
        touched.add(q);
      }
    }
    oddS = Sprite(7, 7, [
      [for (final e in m.entries) (e.key.$1, e.key.$2, e.value)]
    ]);
    odd = rng.nextInt(n * n);
    miss = List.filled(n * n, 0);
    pop = List.generate(n * n, (_) => Spring(0, k: 380, d: 20));
    wob = List.generate(n * n, (_) => Spring(0, k: 700, d: 9));
    limit = max(3.5, 9 - round * .3);
    left = limit;
    t = 0;
    out = -1;
  }

  @override
  void update(double dt) {
    t += dt;
    react = max(0, react - dt);
    for (var i = 0; i < miss.length; i++) {
      miss[i] = max(0, miss[i] - dt);
      if (out < 0 && t > delay(i)) pop[i].target = 1;
      pop[i].step(dt);
      wob[i].step(dt);
    }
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
    if (t > .4) left -= dt; // grace while the grid builds
    if (left <= 0) {
      left = 0;
      ctl.end();
    }
  }

  void down(Offset c) {
    if (ctl.over || out >= 0 || rows == 0) return;
    final gx = ((c.dx - ox) / cs).floor(), gy = ((c.dy - oy) / cs).floor();
    if (gx < 0 || gy < 0 || gx >= n || gy >= n) return;
    final i = gy * n + gx;
    final at = Offset(ox + (gx + .5) * cs, oy + (gy + .5) * cs);
    if (i == odd) {
      final fast = limit - left < limit * .35;
      combo = fast ? combo + 1 : 0;
      final pts = 1 + (fast ? 1 : 0) + (combo >= 3 ? 1 : 0);
      ctl.add(pts, at: at, color: fast ? C.blue : C.orange);
      if (fast) ctl.popText(at - const Offset(0, 5), combo >= 2 ? 'FAST x$combo' : 'FAST', C.blue);
      ctl.bump();
      pop[i].kick(9);
      for (var j = 0; j < pop.length; j++) {
        if (j != i) pop[j].target = 0;
      }
      squash.x = 1.3;
      react = .6;
      good = true;
      out = 0;
    } else {
      miss[i] = .6;
      wob[i].kick(40);
      left = max(0, left - 1.5);
      combo = 0;
      ctl.hit();
      ctl.popText(at, '-1.5s', C.white);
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
          if (combo >= 2) p.text('FAST x$combo', 39, 3.4, size: 1.4, color: C.blue, center: true);

          // mascot
          final mascot = ctl.over
              ? face('shut', 'o')
              : react > 0
                  ? (good ? face('up', 'grin') : face('dot', 'frown'))
                  : bar < .3
                      ? face('side', 'o')
                      : ctl.player;
          final sq = squash.x;
          p.spriteFoot(mascot, 24, 12, scale: 6 / 9, sx: 1 / sq, sy: sq);

          // grid
          final avail = rows - gridTop - 2;
          cs = min(40 / n, avail / n);
          ox = (cols - cs * n) / 2;
          oy = gridTop + max(0.0, (avail - cs * n) / 3);
          final ss = cs * .64;
          for (var i = 0; i < n * n; i++) {
            final gx = i % n, gy = i ~/ n;
            final cx = ox + (gx + .5) * cs + wob[i].x * .4, cy = oy + (gy + .5) * cs;
            final k = pop[i].x;
            if (k <= .02) continue;
            if (out >= 0 && i == odd) {
              final h = cs * .9 * k;
              p.box(cx - h / 2, cy - h / 2, h, h, C.blue, .5);
              p.spriteC(oddS, cx, cy, scale: ss * k / 7);
              continue;
            }
            if (miss[i] > 0) p.box(cx - cs * .45, cy - cs * .45, cs * .9, cs * .9, C.white, .3);
            if (ctl.over && i == odd && (time * 4).floor().isEven) {
              p.box(cx - cs * .45, cy - cs * .45, cs * .9, cs * .9, C.white, .4);
            }
            p.spriteC(i == odd ? oddS : base, cx, cy, scale: ss * k / 7);
          }
        },
      );
}
