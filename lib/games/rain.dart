import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final rainIcon = Sprite.art([
  [
    '..ww............', '..ww.......ww...', '...........ww...', '.......o.o......',
    '.......ooo......', '........o.......', '....ww..........', '....ww..........',
    '................', '................', '................', '......ooooo.....',
    '......o.o.o.....', '......ooooo.....', '......o...o.....', '......ooooo.....',
  ],
  [
    '.........ww.....', '.........ww.....', '................', '..ww............',
    '..ww.......ww...', '...........ww...', '.......o.o......', '.......ooo......',
    '........o.......', '...ww...........', '...ww...........', '........ooooo...',
    '........o.o.o...', '........ooooo...', '........o...o...', '........ooooo...',
  ],
]);

/// Drag to dodge falling blocks. Hearts score and chain blue; near misses pay.
class RainGame extends GameWidget {
  const RainGame(super.ctl, {super.key});
  @override
  State<RainGame> createState() => _RainState();
}

class _Drop {
  double x, y, w, h, vy;
  final double vmax;
  final bool heart, hollow;
  bool passed = false, gone = false;
  _Drop(this.x, this.y, this.w, this.h, this.vy, this.vmax, {this.heart = false, this.hollow = false});
}

class _RainState extends LoopState<RainGame> {
  static const cols = 28, scale = .4, size = 3.6, grav = 90.0;
  final drops = <_Drop>[];
  final body = Spring(cols / 2, k: 380, d: 36); // follows the finger with weight
  final squash = Spring(1, k: 500, d: 18);
  double rows = 0, spawn = .6, heartIn = 2.5, tick = 0, react = 0, anchor = 0, anchorX = 0;
  int combo = 0;
  bool sawHeart = false;

  double get floor => rows - 5;
  double get py => floor - size; // player top

  @override
  void initState() {
    super.initState();
    ctl.hint('DRAG TO MOVE');
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    body.step(dt);
    if (body.x < size / 2 || body.x > cols - size / 2) {
      body.x = body.x.clamp(size / 2, cols - size / 2);
      body.v = 0;
    }
    squash.step(dt);
    react = max(0, react - dt);
    final vmax = min(64.0, 22 + time * .9);

    spawn -= dt;
    if (spawn <= 0) {
      spawn = max(.07, .32 - time * .006) * (.6 + rng.nextDouble() * .8);
      final w = 1.0 + rng.nextInt(3), h = 1.0 + rng.nextInt(2);
      drops.add(_Drop(rng.nextDouble() * (cols - w), -h, w, h, vmax * .3,
          vmax * (.8 + rng.nextDouble() * .4), hollow: rng.nextBool()));
    }
    heartIn -= dt;
    if (heartIn <= 0) {
      heartIn = 1.8 + rng.nextDouble() * 1.8;
      drops.add(_Drop(rng.nextDouble() * (cols - 2.8), -3, 2.8, 2.4, vmax * .2, vmax * .45, heart: true));
      if (!sawHeart) {
        sawHeart = true;
        ctl.hint('CATCH THE HEARTS');
      }
    }
    tick += dt;
    if (tick >= 3) {
      tick -= 3;
      ctl.add(1, at: Offset(body.x, py - 1));
    }

    final px = body.x, l = px - size / 2, r = px + size / 2;
    for (final d in drops) {
      d.vy = min(d.vmax, d.vy + grav * dt); // gravity up to terminal velocity
      d.y += d.vy * dt;
      final overX = d.x < r - .4 && d.x + d.w > l + .4, overY = d.y < floor && d.y + d.h > py + .4;
      if (d.heart) {
        if (overX && overY) {
          d.gone = true;
          combo++;
          final blue = combo >= 3;
          ctl.add(1 + min<int>(combo, 4), at: Offset(d.x + 1.4, d.y), color: blue ? C.blue : C.orange);
          if (blue) ctl.popText(Offset(px, py - 4), 'COMBO x$combo', C.blue);
          squash.v = 7;
          react = .5;
          ctl.bump();
        } else if (d.y > rows) {
          combo = 0;
        }
        continue;
      }
      if (overX && overY) {
        ctl.end();
        return;
      }
      if (!d.passed && d.y > py + size / 2) {
        d.passed = true;
        final gap = d.x >= r ? d.x - r : l - (d.x + d.w);
        if (gap >= 0 && gap < 1.2) {
          ctl.add(1, at: Offset(px, py - 1), color: C.white);
          ctl.popText(Offset(px, py - 3.5), 'CLOSE!');
          ctl.tap();
        }
      }
    }
    drops.removeWhere((d) => d.gone || d.y > rows + 1);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (c) {
          anchor = c.dx;
          anchorX = body.target;
        },
        onMove: (c) => body.target = (anchorX + c.dx - anchor).clamp(size / 2, cols - size / 2),
        paint: (p) {
          rows = p.rows;
          for (final d in drops) {
            if (d.heart) {
              p.sprite(heartArt, d.x, d.y, scale: .4);
              continue;
            }
            // faint motion streak on fast blocks
            final len = d.vy * .05;
            if (len > 1) p.rect(d.x, d.y - len, d.w, len, C.white.withValues(alpha: .07));
            d.hollow ? p.box(d.x, d.y, d.w, d.h, C.white, .34) : p.rect(d.x, d.y, d.w, d.h, C.white);
          }
          p.rect(0, floor, cols.toDouble(), .34, C.orange);
          final s = ctl.over ? face('shut', 'o') : react > 0 ? face('up', 'grin') : ctl.player;
          final lean = 1 + min<double>(.25, body.v.abs() * .005), k = squash.x;
          p.spriteFoot(s, body.x, floor, scale: scale, sx: lean / k, sy: k / lean);
          if (combo >= 2) p.text('COMBO $combo', cols / 2, 1.5, size: 1.4, color: C.blue, center: true);
        },
      );
}
