import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final hopIcon = Sprite.art([
  [
    '................', '................', '................', '...........ww...',
    '...........ww...', '................', '................', '................',
    '................', '..ooooo.........', '..o.o.o.........', '..ooooo......o..',
    '..o...o.....ooo.', '..ooooo....ooooo', 'wwwwwwwwwwwwwwww', '................',
  ],
  [
    '................', '................', '..........b..b..', '....ooooo.......',
    '....o.o.o..b....', '....ooooo.......', '....o...o.......', '....ooooo.......',
    '................', '................', '................', '......o.........',
    '.....ooo........', '....ooooo.......', 'wwwwwwwwwwwwwwww', '................',
  ],
  [
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '......ooooooo...', '..o...o.o.o.o...',
    '.ooo..ooooooo...', 'ooooo.ooooooo...', 'wwwwwwwwwwwwwwww', '................',
  ],
]);

/// Runner: tap to jump, hold for higher. Clear blocks and spikes, grab coins.
class HopGame extends GameWidget {
  const HopGame(super.ctl, {super.key});
  @override
  State<HopGame> createState() => _HopState();
}

class _Ob {
  double x;
  final double w, h;
  final bool spike;
  bool passed = false;
  double clear = 99; // smallest gap above it while jumping over
  _Ob(this.x, this.w, this.h, this.spike);
}

class _Coin {
  double x;
  final double h;
  _Coin(this.x, this.h);
}

class _HopState extends LoopState<HopGame> {
  static const cols = 32, px = 6.0, size = 4.0, scale = 4 / 9;
  static const jumpV = 48.0, cutV = 18.0, grav = 160.0, fallMax = 70.0;
  static const coyoteT = .08, bufferT = .12;
  final obs = <_Ob>[];
  final coins = <_Coin>[];
  final squash = Spring(1, k: 520, d: 20);
  double rows = 0, y = 0, vy = 0, speed = 16, nextIn = 26, dist = 0, buf = 0, coyote = 0, react = 0;
  int combo = 0;
  bool grounded = true, sawSpike = false, sawTall = false;

  double get gy => (rows * .68).floorToDouble();

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP TO JUMP - HOLD FOR HIGHER');
  }

  void jump() {
    vy = jumpV;
    buf = 0;
    coyote = 0;
    grounded = false;
    squash.x = 1.3; // stretch on take-off
    ctl.sfx('jump');
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    speed = min(38, 16 + time * .4);
    final dx = speed * dt;
    dist += dx;
    buf = max(0, buf - dt);
    coyote = grounded ? coyoteT : max(0, coyote - dt);
    react = max(0, react - dt);
    if (buf > 0 && coyote > 0) jump();
    if (!grounded) {
      vy = max(-fallMax, vy - grav * dt);
      y += vy * dt;
      if (y <= 0) {
        y = 0;
        squash.x = 1 - min(.4, -vy / fallMax * .45); // land squash scales with impact
        vy = 0;
        grounded = true;
      }
    }
    squash.step(dt);

    nextIn -= dx;
    if (nextIn <= 0) {
      final spike = rng.nextDouble() < .4;
      final tier = 1 + rng.nextInt(min(3, 1 + time ~/ 8));
      final h = spike ? 1.0 + tier : tier * 1.5;
      final w = spike ? h * 2 - 1 : 1.5 + rng.nextInt(2) * 1.5;
      obs.add(_Ob(cols + 1, w, h, spike));
      if (spike && !sawSpike) {
        sawSpike = true;
        ctl.hint('SPIKES! JUMP OVER');
      } else if (h >= 4 && !sawTall) {
        sawTall = true;
        ctl.hint('TALL ONE! HOLD TO JUMP HIGHER');
      }
      if (rng.nextDouble() < .6) coins.add(_Coin(cols + 1 + w / 2, min(6.5, h + 2 + rng.nextDouble() * 1.5)));
      nextIn = speed * (.6 + rng.nextDouble() * .5) + w + 6;
    }

    final l = px - size / 2 + .5, r = px + size / 2 - .5;
    for (final o in obs) {
      o.x -= dx;
      final sh = o.spike ? .6 : 0;
      if (l < o.x + o.w - sh && r > o.x + sh) {
        o.clear = min(o.clear, y - o.h);
        if (y < o.h - (o.spike ? .5 : 0)) {
          ctl.end();
          return;
        }
      }
      if (!o.passed && o.x + o.w < l) {
        o.passed = true;
        final close = o.clear < 1;
        ctl.add(close ? 2 : 1, at: Offset(o.x + o.w / 2, gy - o.h - 1), color: close ? C.blue : C.orange);
        if (close) ctl.popText(Offset(px, gy - y - size - 2), 'CLOSE!', C.blue);
      }
    }
    obs.removeWhere((o) => o.x + o.w < -2);

    final mid = Offset(px, y + size / 2);
    coins.removeWhere((c) {
      c.x -= dx;
      if ((c.x - mid.dx).abs() < 3 && (c.h + 1.2 - mid.dy).abs() < 3) {
        combo++;
        final blue = combo >= 3;
        ctl.add(2 + min(combo ~/ 3, 3), at: Offset(c.x, gy - c.h - 1.2), color: blue ? C.blue : C.orange);
        if (blue) ctl.popText(Offset(c.x, gy - c.h - 4), 'COMBO x$combo', C.blue);
        react = .5;
        ctl.bump();
        return true;
      }
      if (c.x < -2) {
        combo = 0;
        return true;
      }
      return false;
    });
  }

  void down() {
    if (ctl.over) return;
    buf = bufferT; // jumps now if grounded/coyote, else on touchdown
    if (coyote > 0) jump();
  }

  void up() {
    if (vy > cutV) vy = cutV; // release early = short hop
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (_) => down(),
        onUp: (_) => up(),
        paint: (p) {
          rows = p.rows;
          final g = gy;
          p.rect(0, g, cols.toDouble(), .34, C.orange);
          for (var i = 0; i < 10; i++) {
            p.rect(i * 4 - dist % 4, g + 1.5, 1.5, .34, C.white.withValues(alpha: .35));
            p.rect(i * 6 - dist * .5 % 6, g + 3, 1, .34, C.orange.withValues(alpha: .35));
          }
          for (final o in obs) {
            if (o.spike) {
              final n = o.h.round();
              for (var k = 0; k < n; k++) {
                p.rect(o.x + n - 1 - k, g - n + k, k * 2 + 1.0, 1, C.orange);
              }
            } else {
              p.rect(o.x, g - o.h, o.w, o.h, C.white);
              p.rect(o.x, g - o.h, o.w, .34, C.orange);
            }
          }
          for (final c in coins) {
            p.spriteC(coinArt, c.x, g - c.h - 1.2, scale: .34, frame: (time * 8).floor());
          }
          final s = ctl.over ? face('shut', 'o') : react > 0 ? face('up', 'grin') : ctl.player;
          final k = squash.x;
          p.spriteFoot(s, px, g - y, scale: scale, sx: 1 / k, sy: k);
          if (combo >= 2) p.text('COMBO $combo', cols / 2, 1.5, size: 1.4, color: C.blue, center: true);
        },
      );
}
