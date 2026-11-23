import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final lanesIcon = Sprite.art([
  [
    '.ooo.woooow.....', '.ooo..oooo......', '.....w....w..b..', '............bbb.',
    '.....w....w..b..', '................', '.....w....w.....', '................',
    '.....w....w.....', '................', '.....ooooow.....', '.....o.o.o......',
    '.....ooooow.....', '.....o...o......', '.....ooooow.....', '................',
  ],
  [
    '................', '.....w....w.....', '................', '.....w....w.....',
    '.ooo..oooo......', '.ooo.woooow.....', '.............b..', '.....w....w.bbb.',
    '.............b..', '.....w....w.....', '...........ooooo', '.....w....wo.o.o',
    '...........ooooo', '.....w....wo...o', '...........ooooo', '.....w....w.....',
  ],
]);

/// Three lanes; tap a side (or swipe) to change lane. Dodge blocks, grab stars.
class LanesGame extends GameWidget {
  const LanesGame(super.ctl, {super.key});
  @override
  State<LanesGame> createState() => _LanesState();
}

class _Row {
  double y;
  final List<bool> block;
  int star;
  bool passed = false;
  _Row(this.y, this.block, this.star);
}

class _LanesState extends LoopState<LanesGame> {
  static const cols = 30, lw = 10.0, size = 3.6, scale = .4, bh = 2.5;
  final rowsList = <_Row>[];
  final body = Spring(15, k: 360, d: 32); // lane slide with a soft overshoot
  final squash = Spring(1, k: 500, d: 18);
  double rows = 0, speed = 26, gapIn = 0, sinceMove = 9, scroll = 0, react = 0;
  int lane = 1, combo = 0, laneBefore = 1;
  bool sawStar = false, sawDouble = false;

  double get py => rows - 10; // player top
  double laneX(int i) => i * lw + lw / 2;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP LEFT OR RIGHT TO SWITCH LANES');
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    speed = min(68, 26 + time * .8);
    scroll += speed * dt;
    sinceMove += dt;
    react = max(0, react - dt);
    body.target = laneX(lane);
    body.step(dt);
    squash.step(dt);

    gapIn -= speed * dt;
    if (gapIn <= 0) {
      gapIn = speed * max(.45, .85 - time * .006) + 6 + rng.nextDouble() * 10;
      final open = rng.nextInt(3), other = (open + 1 + rng.nextInt(2)) % 3;
      final two = rng.nextDouble() < min(.75, .25 + time * .012);
      final block = [for (var i = 0; i < 3; i++) i != open && (two || i == other)];
      final star = rng.nextDouble() < .3 ? open : -1;
      rowsList.add(_Row(-bh, block, star));
      if (star >= 0 && !sawStar) {
        sawStar = true;
        ctl.hint('GRAB BLUE STARS FOR BONUS');
      } else if (two && !sawDouble) {
        sawDouble = true;
        ctl.hint('ONE LANE OPEN - FIND IT');
      }
    }

    final px = body.x, pl = px - size / 2 + .5, pr = px + size / 2 - .5;
    for (final r in rowsList) {
      r.y += speed * dt;
      if (r.y < py + size - .4 && r.y + bh > py + .4) {
        for (var i = 0; i < 3; i++) {
          if (r.block[i] && pl < i * lw + lw - 1 && pr > i * lw + 1) {
            ctl.end();
            return;
          }
        }
        if (r.star >= 0 && (px - laneX(r.star)).abs() < 3.5) {
          combo++;
          final at = Offset(laneX(r.star), r.y + bh / 2);
          r.star = -1;
          ctl.add(4 + min(combo, 4), at: at, color: C.blue);
          if (combo >= 2) ctl.popText(Offset(px, py - 4), 'COMBO x$combo', C.blue);
          squash.v = 7;
          react = .5;
          ctl.bump();
        }
      }
      if (!r.passed && r.y > py + size) {
        r.passed = true;
        if (r.star >= 0) combo = 0;
        final close = sinceMove < .3;
        ctl.add(close ? 2 : 1, at: Offset(px, py - 1), color: close ? C.white : C.orange);
        if (close) ctl.popText(Offset(px, py - 3.5), 'CLOSE!');
      }
    }
    rowsList.removeWhere((r) => r.y > rows + 1);
  }

  void goTo(int n) {
    n = n.clamp(0, 2);
    if (n == lane || ctl.over) return;
    lane = n;
    sinceMove = 0;
    ctl.tap();
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (c) {
          laneBefore = lane;
          goTo(lane + (c.dx < cols / 2 ? -1 : 1));
        },
        // a swipe overrides the half-screen tap that started it
        onSwipe: (dx, _) {
          if (dx != 0) goTo(laneBefore + dx);
        },
        paint: (p) {
          rows = p.rows;
          final dash = C.white.withValues(alpha: .18);
          for (var y = -(scroll % 6); y < rows; y += 6) {
            p.rect(lw - .17, y, .34, 3, dash);
            p.rect(lw * 2 - .17, y, .34, 3, dash);
          }
          for (final r in rowsList) {
            for (var i = 0; i < 3; i++) {
              if (!r.block[i]) continue;
              final x = i * lw + 1;
              p.rect(x, r.y - 2, lw - 2, 2, C.orange.withValues(alpha: .08)); // motion streak
              p.rect(x, r.y, lw - 2, bh, C.orange);
              p.rect(x, r.y, lw - 2, .34, C.white);
            }
            if (r.star >= 0) {
              p.spriteC(starArt, laneX(r.star), r.y + bh / 2, scale: .36 + sin(time * 10) * .03);
            }
          }
          final s = ctl.over ? face('shut', 'o') : react > 0 ? face('up', 'grin') : ctl.player;
          final lean = 1 + min<double>(.35, body.v.abs() * .004), k = squash.x;
          p.spriteFoot(s, body.x, py + size, scale: scale, sx: lean / k, sy: k / lean);
          if (combo >= 2) p.text('COMBO $combo', cols / 2, 1.5, size: 1.4, color: C.blue, center: true);
        },
      );
}
