import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final orbitIcon = Sprite.art([
  [
    '......ooooo.....', '.....wowowo.....', '...ww.oooooww...', '..w...o...o..w..',
    '..w...ooooo..w..', '.w............w.', '.w............w.', '.w.....oo.....w.',
    '.w.....oo.....w.', '.w............w.', '.w............w.', '..w........o.w..',
    '..w..........w..', '...ww......ww...', '.....wwwwww.....', '................',
  ],
  [
    '................', '.....wwwwww.....', '...ww......ww...', '..o..........w..',
    '..w..........w..', '.w............w.', '.w.........ooooo', '.w.....oo..o.owo',
    '.w.....oo..ooooo', '.w.........o..wo', '.w.........ooooo', '..w..........w..',
    '..w..........w..', '...ww......ww...', '.....wwwwww.....', '................',
  ],
  [
    '................', '.....wwwwww.....', '...ww......ww...', '..w........b.w..',
    '..o..........w..', '.w............w.', '.w............w.', '.w.....oo.....w.',
    '.w.....oo.....w.', '.w............w.', '.w............w.', '..w..ooooo...w..',
    '..w..o.o.o...w..', '...wwooooo.ww...', '.....owwwow.....', '.....ooooo......',
  ],
]);

/// Circle the centre; tap to swap rings. Dodge white pixels, grab coins.
class OrbitGame extends GameWidget {
  const OrbitGame(super.ctl, {super.key});
  @override
  State<OrbitGame> createState() => _OrbitState();
}

class _Thing {
  double a, r, vr, age = 0, life;
  final double va;
  final int kind; // 0 ring block, 1 flyer, 2 coin
  int near = 0; // 1 = brushed past, 2 = paid out
  _Thing(this.a, this.r, this.va, this.vr, this.life, this.kind);
  bool get live => kind == 2 || (age > .4 && life > .3);
}

class _OrbitState extends LoopState<OrbitGame> {
  static const cols = 32, r1 = 6.4, r2 = 12.0, scale = 4 / 9, hitR = 3.0, nearR = 4.8, coinR = 3.5;
  final things = <_Thing>[];
  final radius = Spring(r2, k: 260, d: 22); // ring swap with a soft overshoot
  final squash = Spring(1, k: 500, d: 18);
  double rows = 0, a = -pi / 2, w = 0, spawn = 1.4, coinIn = .6, lap = 0, react = 0;
  int ring = 1, combo = 0;
  bool sawBlock = false, sawFlyer = false;

  Offset pos(double a, double r) => Offset(cols / 2 + cos(a) * r, rows / 2 + sin(a) * r);

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP TO SWITCH RINGS');
  }

  void firstSight(int kind) {
    if (kind == 0 && !sawBlock) {
      sawBlock = true;
      ctl.hint('BLOCKS AHEAD! SWITCH RINGS');
    } else if (kind == 1 && !sawFlyer) {
      sawFlyer = true;
      ctl.hint('PIXELS FLY IN - TIME YOUR SWITCH');
    }
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    w = approach(w, min(3.4, 1.6 + time * .03), 3, dt); // spins up from rest
    a += w * dt;
    lap += w * dt;
    if (lap >= pi * 2) {
      lap -= pi * 2;
      ctl.add(1, at: pos(a, radius.x) - const Offset(0, 3));
    }
    radius.target = ring == 0 ? r1 : r2;
    radius.step(dt);
    squash.step(dt);
    react = max(0, react - dt);

    spawn -= dt;
    if (spawn <= 0) {
      spawn = max(.35, 1.3 - time * .02) * (.7 + rng.nextDouble() * .6);
      if (rng.nextBool()) {
        // ring blocks share one drift speed; never park one beside another on the
        // other ring, so there is always a way through
        final na = a + pi + (rng.nextDouble() - .5) * 1.5, nr = rng.nextBool() ? r1 : r2;
        final blocked = things.any((t) => t.kind == 0 && t.r != nr && cos(t.a - na) > cos(1.0));
        if (!blocked) {
          things.add(_Thing(na, nr, -.5, 0, 5 + rng.nextDouble() * 2, 0));
          firstSight(0);
        }
      } else {
        // flyers start slow far out and accelerate inward
        things.add(_Thing(a + 1.2 + rng.nextDouble() * (pi * 2 - 2.4), 24, 0, -4, 9, 1));
        firstSight(1);
      }
    }
    coinIn -= dt;
    if (coinIn <= 0 && things.where((t) => t.kind == 2).length < 3) {
      coinIn = 1 + rng.nextDouble() * 1.2;
      things.add(_Thing(a + pi * (.5 + rng.nextDouble()), rng.nextBool() ? r1 : r2, 0, 0, 8, 2));
    }

    final me = pos(a, radius.x), flyMax = 14 + time * .2;
    things.removeWhere((t) {
      if (t.kind == 1) t.vr = max(-flyMax, t.vr - 30 * dt);
      t.a += t.va * dt;
      t.r += t.vr * dt;
      t.age += dt;
      t.life -= dt;
      final at = pos(t.a, t.r), d = (at - me).distance;
      if (t.kind == 2) {
        if (d < coinR) {
          combo++;
          final blue = combo >= 3;
          ctl.add(2 + min(combo ~/ 3, 3), at: at, color: blue ? C.blue : C.orange);
          if (blue) ctl.popText(me - const Offset(0, 4), 'COMBO x$combo', C.blue);
          squash.v = 7;
          react = .5;
          ctl.bump();
          return true;
        }
        if (t.life <= 0) combo = 0;
      } else if (t.live) {
        if (d < hitR) {
          ctl.end();
          return false;
        }
        if (d < nearR) {
          t.near = max(t.near, 1);
        } else if (t.near == 1) {
          t.near = 2;
          ctl.add(1, at: me - const Offset(0, 3), color: C.white);
          ctl.popText(me - const Offset(0, 5), 'CLOSE!');
        }
      }
      return t.life <= 0 || t.r < .5;
    });
  }

  void swap() {
    if (ctl.over) return;
    ring = 1 - ring;
    squash.v = -6;
    ctl.sfx('jump', pitch: ring == 1 ? 1.2 : .9);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (_) => swap(),
        paint: (p) {
          rows = p.rows;
          final target = ring == 0 ? r1 : r2;
          for (final rr in [r1, r2]) {
            final n = rr == r1 ? 36 : 64;
            final col = rr == target ? C.orange.withValues(alpha: .45) : C.white.withValues(alpha: .18);
            for (var i = 0; i < n; i++) {
              final o = pos(i / n * pi * 2 + time * .2, rr);
              p.rect(o.dx - .17, o.dy - .17, .34, .34, col);
            }
          }
          final c = pos(0, 0), cs = 2 + sin(time * 6) * .3;
          p.rect(c.dx - cs / 2, c.dy - cs / 2, cs, cs, combo >= 3 ? C.blue : C.orange);
          for (final t in things) {
            final o = pos(t.a, t.r);
            if (t.kind == 2) {
              p.spriteC(coinArt, o.dx, o.dy, scale: .34, frame: (time * 8).floor());
              continue;
            }
            final s = min(1.0, t.age / .4) * min(1.0, t.life / .3);
            if (t.kind == 1) {
              // low-alpha streak behind the flyer, longer when faster
              for (var k = 1; k <= 3; k++) {
                final tr = pos(t.a, t.r - t.vr * .025 * k);
                p.rectScaled(tr.dx - .5, tr.dy - .5, 1, 1, s, C.white.withValues(alpha: .25 - k * .06));
              }
            }
            p.rectScaled(o.dx - 1, o.dy - 1, 2, 2, s, t.live ? C.white : C.white.withValues(alpha: .4));
          }
          final sp = ctl.over ? face('shut', 'o') : react > 0 ? face('up', 'grin') : ctl.player;
          final me = pos(a, radius.x), k = squash.x;
          p.spriteC(sp, me.dx, me.dy, scale: scale, sx: 1 / k, sy: k);
          if (combo >= 2) p.text('COMBO $combo', cols / 2, 1.5, size: 1.4, color: C.blue, center: true);
        },
      );
}
