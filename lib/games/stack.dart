import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final stackIcon = Sprite.art([
  [
    '................', '................', '................', '................',
    '.....oooooo.....', '................', '....oooooooo....', '................',
    '....oooooooo....', '................', '...oooooooooo...', '................',
    '...oooooooooo...', '................', '..oooooooooooo..', '................',
  ],
  [
    '................', '................', '......oooooo....', '................',
    '.....oooooo.....', '................', '....oooooooo....', '................',
    '....oooooooo....', '................', '...oooooooooo...', '................',
    '...oooooooooo...', '................', '..oooooooooooo..', '................',
  ],
]);

/// Tap to drop the sliding block; it falls under gravity and lands with a
/// squash. Overhang is sliced off and tumbles away. Perfect drops chain blue
/// and grow the block back.
class StackGame extends GameWidget {
  const StackGame(super.ctl, {super.key});
  @override
  State<StackGame> createState() => _StackState();
}

class _Piece {
  double x, y, w, vx, vy;
  _Piece(this.x, this.y, this.w, this.vx, this.vy);
}

class _StackState extends LoopState<StackGame> {
  static const cols = 24, hover = 6.0, g = 220.0;
  final blocks = <(double, double, bool)>[(6, 12, false)]; // x, w, perfect
  final debris = <_Piece>[];
  double x = -12, w = 12, dir = 1, speed = 11, cam = 0, rows = 40;
  int combo = 0;

  // the block in flight after a tap: height above its slot and fall speed
  bool dropping = false;
  double dropH = 0, dropV = 0;

  // player physics + squash
  double py = 0, pv = 0; // height above the top block, velocity
  final squash = Spring(1, k: 520, d: 22);
  final land = Spring(0, k: 600, d: 20); // tower top dip

  double rowY(int i) => rows - 6 - i + cam;

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP TO DROP THE BLOCK');
  }

  @override
  void update(double dt) {
    if (dropping) {
      dropV += g * dt;
      dropH -= dropV * dt;
      if (dropH <= 0) _land();
    } else {
      x += dir * speed * dt;
      if (x + w > cols && dir > 0) dir = -1;
      if (x < 0 && dir < 0) dir = 1;
    }
    for (final d in debris) {
      d.vy += g * .6 * dt;
      d.x += d.vx * dt;
      d.y += d.vy * dt;
    }
    debris.removeWhere((d) => d.y > rows + 6);
    cam = approach(cam, max(0.0, blocks.length - rows * .5), 5, dt);
    // player: simple ballistic hop back onto the tower
    if (py > 0 || pv != 0) {
      pv -= 160 * dt;
      py += pv * dt;
      if (py <= 0) {
        py = 0;
        pv = 0;
        squash.x = .7; // land squash
      }
    }
    squash.step(dt);
    land.step(dt);
  }

  void tapDown() {
    if (ctl.over || dropping) return;
    dropping = true;
    dropH = hover;
    dropV = 6;
    ctl.tap();
  }

  void _land() {
    dropping = false;
    final top = blocks.last;
    final y = rowY(blocks.length);
    final left = max(x, top.$1), right = min(x + w, top.$1 + top.$2);
    if (right - left <= 0) {
      debris.add(_Piece(x, y, w, dir * 4, 0));
      ctl.end();
      return;
    }
    final perfect = (x - top.$1).abs() < .5;
    if (perfect) {
      x = top.$1;
      combo++;
      if (combo >= 3) w = min(w + 1, 16);
      ctl.flash(C.blue, .14);
      ctl.popText(Offset(x + w / 2, y - 4), combo > 1 ? 'PERFECT x$combo' : 'PERFECT', C.blue);
      ctl.bump();
    } else {
      combo = 0;
      // sliced overhang tumbles away, flung outward
      if (x < left) debris.add(_Piece(x, y, left - x, -6, -8));
      if (x + w > right) debris.add(_Piece(right, y, x + w - right, 6, -8));
      x = left;
      w = right - left;
      ctl.hit();
    }
    blocks.add((x, w, perfect));
    land.v = 18; // tower dips and springs back
    pv = 26; // player hops
    py = .01;
    squash.x = 1.35;
    ctl.add(perfect ? 1 + combo : 1, at: Offset(x + w / 2, y), color: perfect ? C.blue : C.orange);
    speed = min(28, 11 + blocks.length * .35);
    dir = blocks.length.isEven ? 1 : -1;
    x = dir > 0 ? -w : cols.toDouble();
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (_) => tapDown(),
        paint: (p) {
          rows = p.rows;
          final dip = land.x * .4;
          for (var i = 0; i < blocks.length; i++) {
            final b = blocks[i], y = rowY(i) + dip * (i / blocks.length);
            if (y > rows || y < -2) continue;
            p.rect(b.$1, y, b.$2, 1, b.$3 ? C.blue : (i.isEven ? C.orange : C.white));
          }
          for (final d in debris) {
            p.rect(d.x, d.y, d.w, 1, C.orange.withValues(alpha: .55));
          }
          final top = blocks.last, ty = rowY(blocks.length - 1) + dip;
          final sq = squash.x; // >1 tall, <1 flat
          p.spriteFoot(ctl.over ? face('shut', 'o') : ctl.player, top.$1 + top.$2 / 2, ty - py,
              scale: 1 / 3, sx: 1 / sq, sy: sq);
          if (!ctl.over) {
            final y = rowY(blocks.length) - (dropping ? dropH : hover);
            p.rect(x, y, w, 1, C.orange);
            p.rect(x, y, w, .3, C.white);
            if (!dropping) {
              // faint guide where it would land
              p.rect(x, rowY(blocks.length), w, 1, C.orange.withValues(alpha: .12));
            }
          }
          if (combo >= 2) p.text('COMBO $combo', cols / 2, 2, size: 1.6, color: C.blue, center: true);
        },
      );
}
