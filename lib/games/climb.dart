import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final climbIcon = Sprite.art([
  [
    '......wwww......', '......w..wooooo.', '......w..wooooo.', '......wwww......',
    '......w..w......', '......w..w......', '.ooooowwww......', '.ooooow..w......',
    '......w..w......', '......wwww......', '.ooooow..w......', '.o.o.ow..w......',
    '.ooooowwww......', '.o...ow..w......', '.ooooow..w......', '......wwww......',
  ],
  [
    '......w..wooooo.', '......wwww......', '......w..w......', '......w..w......',
    '......wwwwooooo.', '......w..wooooo.', '......w..w......', '......wwww......',
    '......w..w......', '.ooooow..w......', '.ooooowwwwooooo.', '......w..wo.o.o.',
    '......w..wooooo.', '......wwwwo...o.', '......w..wooooo.', '......w..w......',
  ],
]);

/// Tap a side to step to it and climb. Branches on your side end the run, and
/// so does the draining time bar.
class ClimbGame extends GameWidget {
  const ClimbGame(super.ctl, {super.key});
  @override
  State<ClimbGame> createState() => _ClimbState();
}

class _ClimbState extends LoopState<ClimbGame> {
  static const cols = 28, step = 7.0, scale = 3.5 / 9, mid = 14.0;
  final branches = <int>[0, 0, 0]; // per level: -1 left, 0 none, 1 right
  final body = Spring(8.5, k: 420, d: 30); // side-to-side
  final hop = Spring(0, k: 380, d: 22); // vertical bounce per step
  final squash = Spring(1, k: 520, d: 18);
  double rows = 0, cam = 0, bar = 1, lastTap = -9, react = 0, deadAt = -1;
  int n = 0, side = -1, streak = 0;
  bool warnedLow = false;

  int br(int i) {
    while (branches.length <= i) {
      branches.add(branches.last != 0 && rng.nextDouble() < .5 ? 0 : (rng.nextBool() ? -1 : 1));
    }
    return i < 0 ? 0 : branches[i];
  }

  double levelY(num i) => rows - 10 - (i.toDouble() - cam) * step;
  double sideX(int s) => s < 0 ? 8.5 : 19.5;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP A SIDE TO CLIMB - DODGE BRANCHES');
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    cam = approach(cam, n.toDouble(), 14, dt);
    body.target = sideX(side);
    body.step(dt);
    hop.step(dt);
    squash.step(dt);
    react = max(0, react - dt);
    bar -= min(.5, .14 + n * .004) * dt;
    if (bar < .3 && !warnedLow) {
      warnedLow = true;
      ctl.hint('TIMER LOW! KEEP CLIMBING');
    }
    if (bar <= 0) {
      bar = 0;
      deadAt = time;
      ctl.end();
    }
  }

  void climb(Offset c) {
    if (ctl.over || rows == 0) return;
    side = c.dx < cols / 2 ? -1 : 1;
    if (br(n + 1) == side) {
      deadAt = time; // knocked up, then falls (animated in paint)
      ctl.end();
      return;
    }
    n++;
    streak = time - lastTap < .35 ? streak + 1 : 0;
    lastTap = time;
    bar = min(1, bar + .07 + (streak >= 5 ? .02 : 0));
    hop.v = 16;
    squash.x = 1.25;
    final at = Offset(sideX(side), levelY(n) - 5);
    if (n % 10 == 0) {
      ctl.add(5, at: at, color: C.blue);
      ctl.popText(at - const Offset(0, 2.5), '$n STEPS!', C.blue);
      react = .5;
      ctl.bump();
    } else {
      ctl.add(1, at: at);
      ctl.tap();
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: climb,
        paint: (p) {
          rows = p.rows;
          // ladder
          p.rect(mid - 2.5, 0, .5, rows, C.white);
          p.rect(mid + 2, 0, .5, rows, C.white);
          final lo = cam.floor() - 2, hi = (cam + rows / step).ceil() + 2;
          for (var i = lo; i <= hi; i++) {
            final y = levelY(i);
            p.rect(mid - 2.5, y - .34, 5, .34, C.white);
            p.rect(mid - 2.5, y - step / 2 - .34, 5, .34, C.white);
            final b = br(i);
            if (b == 0) continue;
            final x = b < 0 ? 2.5 : mid + 2.5;
            p.rect(x, y - 3, 9, 1.5, C.orange);
            p.rect(x, y - 3, 9, .34, C.white);
            p.rect(b < 0 ? 2.5 : mid + 10.5, y - 3.6, 1, 2.6, C.orange);
          }
          final ground = levelY(0);
          if (ground < rows) p.rect(0, ground, cols.toDouble(), rows - ground, C.orange);
          // player; on death it is knocked off and falls with gravity (paint-time,
          // since update stops at game over)
          final ft = deadAt < 0 ? 0.0 : time - deadAt;
          final fallY = ft * (-14 + 60 * ft); // v0 up, gravity 120
          final s = ctl.over ? face('shut', 'o') : react > 0 ? face('up', 'grin') : ctl.player;
          final k = squash.x;
          p.spriteFoot(s, body.x, levelY(n) - max(0, hop.x) + fallY, scale: scale, sx: 1 / k, sy: k);
          // time bar
          p.box(2, 1, cols - 4, 1.2, C.white.withValues(alpha: .6), .2);
          final low = bar < .3 && (time * 6).floor().isEven;
          p.rect(2.2, 1.2, (cols - 4.4) * bar, .8, streak >= 5 ? C.blue : (low ? C.white : C.orange));
          if (streak >= 5) p.text('FAST x$streak', cols / 2, 3, size: 1.4, color: C.blue, center: true);
        },
      );
}
