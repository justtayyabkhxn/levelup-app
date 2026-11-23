import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final timingIcon = Sprite.art([
  [
    '................', '.....oooooo.....', '.....owoowo.....', '.....oooooo.....',
    '................', '................', '..w.............', 'oowooooooooooooo',
    'o.w..oobboo....o', 'o.w..oobboo....o', 'oowooooooooooooo', '..w.............',
    '................', '................', '................', '................',
  ],
  [
    '................', '.....oooooo.....', '.....owoowo.....', '.....owwwwo.....',
    '................', '......b..b......', '.......w........', 'ooooooowoooooooo',
    'o....oowboo....o', 'o....oowboo....o', 'ooooooowoooooooo', '.......w........',
    '................', '................', '................', '................',
  ],
  [
    '................', '.....oooooo.....', '.....owoowo.....', '.....oooooo.....',
    '................', '................', '............w...', 'oooooooooooowooo',
    'o....oobboo.w..o', 'o....oobboo.w..o', 'oooooooooooowooo', '............w...',
    '................', '................', '................', '................',
  ],
]);

/// Cursor runs along a thick bar and bounces off soft spring ends. Tap inside
/// the orange zone; the blue centre is PERFECT. Zone moves and shrinks, cursor
/// speeds up. Miss = over.
class TimingGame extends GameWidget {
  const TimingGame(super.ctl, {super.key});
  @override
  State<TimingGame> createState() => _TimingState();
}

class _TimingState extends LoopState<TimingGame> {
  static const cols = 32, x0 = 2.0, bw = 28.0, bh = 4.0;
  double rows = 0, cx = 0, v = 12, spd = 12, zw = 8, zwv = 8, ring = 0, grin = 0;
  int combo = 0, hits = 0;
  bool sawTiny = false;
  final zc = Spring(18, k: 160, d: 18); // zone glides to its new spot
  final pulse = Spring(1, k: 500, d: 18); // cursor squash on tap
  final hop = Spring(0, k: 220, d: 12); // face hop

  double get pw => max(1.2, zwv * .3);
  double get by => rows * .55;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP IN THE ORANGE ZONE');
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    // constant speed inside the bar; past an end a stiff spring turns it
    // around (elastic, so it leaves at the speed it came in)
    final k = spd * spd / (.9 * .9); // ~0.9 cell overshoot at any speed
    if (cx > bw) {
      v -= k * (cx - bw) * dt;
    } else if (cx < 0) {
      v -= k * cx * dt;
    } else {
      v = v.sign * spd;
    }
    cx += v * dt;
    zc.step(dt);
    zwv = approach(zwv, zw, 10, dt);
    pulse.step(dt);
    hop.step(dt);
    ring = max(0, ring - dt * 3);
    grin = max(0, grin - dt);
  }

  void tapBar() {
    if (ctl.over || rows == 0) return;
    pulse.x = .55;
    final d = (cx - zc.x).abs(), at = Offset(x0 + cx, by - 1.5);
    if (d > zwv / 2 + .15) {
      ctl.popText(at, 'MISS', C.white);
      ctl.end();
      return;
    }
    hits++;
    ring = 1;
    if (d <= pw / 2 + .15) {
      combo++;
      grin = .6;
      hop.v = 26;
      ctl.add(3 + combo - 1, at: at, color: C.blue);
      ctl.popText(at + const Offset(0, -3), combo > 1 ? 'PERFECT x$combo' : 'PERFECT', C.blue);
      ctl.bump();
    } else {
      combo = 0;
      ctl.add(1, at: at);
      ctl.tap();
      if (hits == 2) ctl.hint('HIT BLUE FOR PERFECT');
    }
    zw = max(1.8, zw * .92);
    if (zw < 3.2 && !sawTiny) {
      sawTiny = true;
      ctl.hint('TINY ZONE. FOCUS!');
    }
    final old = zc.target;
    for (var i = 0; i < 8 && (zc.target - old).abs() < 5; i++) {
      zc.target = zw / 2 + rng.nextDouble() * (bw - zw);
    }
    spd = min(48, spd + 1.1);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (_) => tapBar(),
        paint: (p) {
          rows = p.rows;
          final y = by;
          final f = ctl.over
              ? face('shut', 'o')
              : grin > 0
                  ? face('up', 'grin')
                  : zwv < 3.2
                      ? face('wide', 'flat')
                      : ctl.player;
          final sq = 1 + hop.v * .006;
          p.spriteFoot(f, cols / 2, y - 3 - max(0, hop.x), scale: 4 / 9, sx: 1 / sq, sy: sq);
          // bar
          p.box(x0 - .6, y - .6, bw + 1.2, bh + 1.2, C.orange, .4);
          final zl = x0 + zc.x - zwv / 2;
          p.rect(zl, y, zwv, bh, C.orange);
          p.rect(zl, y, zwv, .3, C.white);
          p.rect(x0 + zc.x - pw / 2, y, pw, bh, C.blue);
          if (ring > 0) {
            final g = (1 - ring) * 2.5;
            p.box(zl - g, y - g, zwv + g * 2, bh + g * 2, C.white.withValues(alpha: ring * .8), .25);
          }
          // chunky cursor, squashes on tap
          final s = pulse.x, cw = 1.4 / s, ch = (bh + 2.6) * s;
          p.rect(x0 + cx - cw / 2 - .25, y + bh / 2 - ch / 2 - .25, cw + .5, ch + .5, C.ink);
          p.rect(x0 + cx - cw / 2, y + bh / 2 - ch / 2, cw, ch, C.white);
          if (combo >= 2) p.text('COMBO $combo', cols / 2, y + bh + 3, size: 1.6, color: C.blue, center: true);
        },
      );
}
