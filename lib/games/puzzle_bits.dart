// Small helpers shared by the puzzle games (merge, sweep, slide, flip, pairs).
import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

/// 3x5 pixel digits.
final pixDigits = [
  for (final d in const [
    ['ooo', 'o.o', 'o.o', 'o.o', 'ooo'], ['.o.', 'oo.', '.o.', '.o.', 'ooo'],
    ['ooo', '..o', 'ooo', 'o..', 'ooo'], ['ooo', '..o', '.oo', '..o', 'ooo'],
    ['o.o', 'o.o', 'ooo', '..o', '..o'], ['ooo', 'o..', 'ooo', '..o', 'ooo'],
    ['ooo', 'o..', 'ooo', 'o.o', 'ooo'], ['ooo', '..o', '.o.', '.o.', '.o.'],
    ['ooo', 'o.o', 'ooo', 'o.o', 'ooo'], ['ooo', 'o.o', 'ooo', '..o', 'ooo'],
  ])
    Sprite.rows(d)
];

/// Draws [n] in 3x5 digits with its top-left at (x,y); one digit pixel = [s] cells.
void drawDigits(Px p, int n, double x, double y, double s, Color c) {
  final str = '$n';
  for (var i = 0; i < str.length; i++) {
    p.sprite(pixDigits[str.codeUnitAt(i) - 48], x + i * 4 * s, y, scale: s, tint: c);
  }
}

/// The player's face as a reacting mascot: hops with squash & stretch,
/// shakes its head on mistakes. Step it from update().
class Mascot {
  double h = 0, v = 0; // height above its feet and vertical speed, cells
  final sq = Spring(1, k: 520, d: 22); // >1 tall, <1 flat
  final wob = Spring(0, k: 320, d: 9);

  void hop([double power = 26]) {
    if (h > 0) return;
    v = power;
    h = .01;
    sq.x = 1.25;
  }

  void no() => wob.kick(28);

  void step(double dt) {
    if (h > 0) {
      v -= 160 * dt;
      h += v * dt;
      if (h <= 0) {
        h = 0;
        v = 0;
        sq.x = .78;
      }
    }
    sq.step(dt);
    wob.step(dt);
  }

  void draw(Px p, Sprite s, double cx, double footY, double scale) =>
      p.spriteFoot(s, cx + wob.x * .5, footY - h, scale: scale, sx: 1 / sq.x, sy: sq.x);
}
