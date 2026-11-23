import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final bricksIcon = Sprite.art([
  [
    '................', '.ooo.ooo.ooo.ooo', '.ooo.ooo.ooo.ooo', '................',
    '.www.bbb.www.www', '.www.bbb.www.www', '................', '................',
    '................', '.........ww.....', '.........ww.....', '................',
    '................', '......oooooo....', '......oooooo....', '................',
  ],
  [
    '................', '.ooo.ooo.ooo.ooo', '.ooo.ooo.ooo.ooo', '.........w...w..',
    '.www.bbb.....www', '.www.bbb.....www', '..........ww....', '..........ww....',
    '................', '................', '................', '................',
    '................', '.....oooooo.....', '.....oooooo.....', '................',
  ],
  [
    '................', '.ooo.ooo.ooo.ooo', '.ooo.ooo.ooo.ooo', '................',
    '.www.bbb.....www', '.www.bbb.....www', '................', '................',
    '................', '................', '.......ww.......', '.......ww.......',
    '................', '......oooooo....', '......oooooo....', '................',
  ],
]);

class _Brick {
  final double x, y;
  final bool power;
  final Color col;
  bool alive = true;
  _Brick(this.x, this.y, this.power, this.col);
}

class _Ball {
  double x, y, vx, vy;
  _Ball(this.x, this.y, this.vx, this.vy);
}

/// Breakout. The paddle chases your finger; its motion adds spin to the
/// ball. Bricks drop blue power-ups; clear a wall for a faster one.
class BricksGame extends GameWidget {
  const BricksGame(super.ctl, {super.key});
  @override
  State<BricksGame> createState() => _BricksState();
}

class _BricksState extends LoopState<BricksGame> {
  static const cols = 36, top = 3.0, r = .4, bw = 2.4, ph = .8;
  double rows = 0, px = 18, tx = 18, pv = 0, pw = 6, py = 0, wide = 0, spd = 26, intro = 0;
  double happy = 0, sad = 0;
  int lives = 3, wall = 0, combo = 0;
  bool launched = false, sawDrop = false;
  final bricks = <_Brick>[];
  final balls = <_Ball>[];
  final drops = <List<double>>[]; // x, y, kind (0 wide, 1 multi)
  final dip = Spring(0, k: 500, d: 20); // paddle dip on hit
  final squash = Spring(1, k: 420, d: 16); // face squash

  @override
  void initState() {
    super.initState();
    ctl.hint('DRAG THE PADDLE');
  }

  bool cell(int row, int c) => switch (wall % 4) {
        0 => true,
        1 => (row + c).isEven,
        2 => (c - 7).abs() <= row + .5,
        _ => c % 5 != 2 || row.isEven,
      };

  void buildWall() {
    bricks.clear();
    final n = 6 + min(wall, 3);
    for (var row = 0; row < n; row++) {
      for (var c = 0; c < 15; c++) {
        if (!cell(row, c) || (wall >= 4 && rng.nextInt(6) == 0)) continue;
        bricks.add(_Brick(c * bw, 6.0 + row, rng.nextInt(10) == 0, row.isEven ? C.orange : C.white));
      }
    }
    intro = 0;
    spd = min(42, 26 + wall * 3.0);
    resetBall();
  }

  void resetBall() {
    launched = false;
    balls
      ..clear()
      ..add(_Ball(px, py - r, 0, 0));
    drops.clear();
    combo = 0;
  }

  void launch() {
    if (launched || ctl.over) return;
    launched = true;
    final a = (rng.nextDouble() - .5) * .8;
    balls.first
      ..vx = sin(a) * spd
      ..vy = -cos(a) * spd;
    ctl.tap();
  }

  _Brick? brickAt(_Ball b) {
    for (final k in bricks) {
      if (k.alive && b.x + r > k.x && b.x - r < k.x + bw && b.y + r > k.y && b.y - r < k.y + 1) return k;
    }
    return null;
  }

  void smash(_Brick k) {
    k.alive = false;
    combo++;
    final at = Offset(k.x + bw / 2, k.y + .5), hot = combo >= 4;
    ctl.add(1 + combo ~/ 4, at: at, color: hot ? C.blue : k.col);
    if (combo % 8 == 0) ctl.popText(at + const Offset(0, -3), 'COMBO $combo', C.blue);
    ctl.tap();
    happy = .3;
    if (k.power) {
      drops.add([at.dx, at.dy, rng.nextInt(2).toDouble()]);
      if (!sawDrop) {
        sawDrop = true;
        ctl.hint('CATCH THE BLUE DROP');
      }
    }
  }

  void moveBall(_Ball b, double h) {
    b.x += b.vx * h;
    if (b.x < r) b.vx = b.vx.abs();
    if (b.x > cols - r) b.vx = -b.vx.abs();
    if (brickAt(b) case final k?) {
      smash(k);
      b.x -= b.vx * h;
      b.vx = -b.vx;
    }
    b.y += b.vy * h;
    if (b.y < top + r) b.vy = b.vy.abs();
    if (brickAt(b) case final k?) {
      smash(k);
      b.y -= b.vy * h;
      b.vy = -b.vy;
    }
    if (b.vy > 0 && b.y + r >= py && b.y - r <= py + ph && (b.x - px).abs() <= pw / 2 + r) {
      // hit position sets the angle; paddle velocity adds english
      final a = (((b.x - px) / (pw / 2)) * 1.0 + pv * .012).clamp(-1.15, 1.15);
      b.vx = sin(a) * spd;
      b.vy = -cos(a) * spd;
      b.y = py - r;
      dip.v = 12;
      squash.x = .7;
      combo = 0;
      ctl.bump();
    }
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    py = rows - 10;
    if (bricks.isEmpty) buildWall();
    intro += dt;
    wide = max(0, wide - dt);
    pw = approach(pw, wide > 0 ? 10 : 6, 10, dt);
    final old = px;
    px = approach(px, tx.clamp(pw / 2, cols - pw / 2), 24, dt);
    pv = approach(pv, (px - old) / dt, 30, dt);
    dip.step(dt);
    squash.step(dt);
    happy = max(0, happy - dt);
    sad = max(0, sad - dt);
    if (!launched) {
      balls.first
        ..x = px
        ..y = py - r + dip.x * .3;
      return;
    }
    final n = (spd * dt / .3).ceil(), h = dt / n;
    for (final b in balls) {
      for (var i = 0; i < n; i++) {
        moveBall(b, h);
      }
    }
    balls.removeWhere((b) => b.y > rows + 1);
    for (final d in drops) {
      d[1] += 12 * dt;
      if (d[1] >= py - .5 && d[1] <= py + 1.2 && (d[0] - px).abs() < pw / 2 + .8) {
        d[1] = rows + 9;
        ctl.burst(Offset(d[0], py), color: C.blue, count: 8);
        ctl.bump();
        squash.x = 1.3;
        if (d[2] == 0) {
          wide = 10;
          ctl.popText(Offset(px, py - 4), 'WIDE', C.blue);
        } else {
          ctl.popText(Offset(px, py - 4), 'MULTI', C.blue);
          final src = balls.isEmpty ? _Ball(px, py - r, 0, -spd) : balls.first;
          for (final a in [-.5, .5]) {
            balls.add(_Ball(src.x, src.y, sin(a) * spd, -cos(a) * spd));
          }
        }
      }
    }
    drops.removeWhere((d) => d[1] > rows + 1);
    if (balls.isEmpty) {
      lives--;
      ctl.hit();
      ctl.shake(5);
      sad = 1;
      squash.x = .6;
      if (lives <= 0) {
        ctl.end();
        return;
      }
      resetBall();
      return;
    }
    if (bricks.every((k) => !k.alive)) {
      wall++;
      final c = Offset(cols / 2, rows * .35);
      ctl.add(5 * wall, at: c, color: C.blue);
      ctl.popText(c + const Offset(0, -4), 'WALL CLEAR', C.blue);
      ctl.hint('WALL ${wall + 1}. FASTER!');
      ctl.bump();
      happy = 1.2;
      squash.x = 1.4;
      buildWall();
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (c) {
          tx = c.dx;
          launch();
        },
        onMove: (c) => tx = c.dx,
        paint: (p) {
          rows = p.rows;
          for (var i = 0; i < 3; i++) {
            p.sprite(heartArt, 1 + i * 2.4, .8, scale: 1.8 / 7, opacity: i < lives ? 1 : .2);
          }
          p.text('WALL ${wall + 1}', cols - 1.0 - 8, .7, size: 1.2, color: C.white);
          p.rect(0, top - .2, cols.toDouble(), .2, C.orange);
          for (var i = 0; i < bricks.length; i++) {
            final k = bricks[i];
            if (!k.alive) continue;
            final s = backOut(((intro - i * .006) * 4).clamp(0.0, 1.0));
            p.rectScaled(k.x + .1, k.y + .1, bw - .2, .8, s, k.col);
            if (k.power) p.rectScaled(k.x + bw / 2 - .4, k.y + .3, .8, .4, s, C.blue);
          }
          for (final d in drops) {
            final x = d[0] - .8, y = d[1] - .5;
            p.rect(x, y, 1.6, 1, C.blue);
            p.rect(x + .3, y + .3, d[2] == 0 ? 1 : .35, .3, C.white);
            if (d[2] == 1) p.rect(x + .95, y + .3, .35, .3, C.white);
          }
          for (final b in balls) {
            if (launched) {
              for (var j = 3; j >= 1; j--) {
                final k = j * .016, s = r * (1 - j * .2);
                p.rect(b.x - b.vx * k - s, b.y - b.vy * k - s, s * 2, s * 2,
                    C.orange.withValues(alpha: .5 - j * .12));
              }
            }
            p.rect(b.x - r, b.y - r, r * 2, r * 2, C.white);
          }
          final y = py + dip.x * .3;
          p.rect(px - pw / 2, y, pw, ph, C.orange);
          p.rect(px - pw / 2, y, pw, .25, C.white);
          final low = launched && balls.any((b) => b.vy > 0 && b.y > py - 8);
          final f = ctl.over
              ? face('shut', 'o')
              : sad > 0
                  ? face('shut', 'frown')
                  : happy > 0
                      ? face('up', 'grin')
                      : low
                          ? face('wide', 'o')
                          : ctl.player;
          final sq = squash.x;
          p.sprite(f, px - 2.25 / sq, y + ph + .3, scale: 4.5 / 9, sx: 1 / sq, sy: sq);
          if (combo >= 4) p.text('x$combo', cols / 2, top + .4, size: 1.2, color: C.blue, center: true);
        },
      );
}
