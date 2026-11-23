import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'puzzle_bits.dart';

/// 16x16 icon frame: 5x5 grid of 2x2 tiles; [lit] tiles orange, [white] tiles white.
List<String> _flipFrame(Set<int> lit, Set<int> white) => [
      for (var y = 0; y < 16; y++)
        [
          for (var x = 0; x < 16; x++)
            () {
              if (x % 3 == 0 || y % 3 == 0) return '.';
              final i = (y ~/ 3) * 5 + x ~/ 3;
              return white.contains(i) ? 'w' : lit.contains(i) ? 'o' : '.';
            }()
        ].join()
    ];

const _plus = {7, 11, 12, 13, 17};
final flipIcon = Sprite.art([
  _flipFrame({for (var i = 0; i < 25; i++) if (!_plus.contains(i)) i}, {}),
  _flipFrame({for (var i = 0; i < 25; i++) i}, {12}),
  _flipFrame({for (var i = 0; i < 25; i++) i}, _plus),
]);

/// Lights out: a tap flips a tile and its four neighbours. Clear the board
/// within the move budget.
class FlipGame extends GameWidget {
  const FlipGame(super.ctl, {super.key});
  @override
  State<FlipGame> createState() => _FlipState();
}

class _FlipState extends LoopState<FlipGame> {
  // 96 cols: 13-cell tiles, 3-cell gaps, 83-cell board
  static const cols = 96, n = 5, ts = 13.0, gap = 3.0, bw = n * (ts + gap) + gap, x0 = (cols - bw) / 2;
  final on = List.filled(n * n, false);
  final due = List.filled(n * n, 0.0); // when each tile starts turning to on[i]
  // flip angle: 0 = dark face up, 1 = lit face up; slight overshoot settles it
  final f = [for (var i = 0; i < n * n; i++) Spring(0, k: 260, d: 20)];
  final mascot = Mascot();
  int level = 0, k = 0, moves = 0, budget = 0, streak = 0;
  bool clearing = false;
  double rows = 160, y0 = 30, clearAt = -9, tapAt = -9, endAt = -1;

  @override
  void initState() {
    super.initState();
    _level();
    ctl.hint('TAP: A TILE AND ITS 4 NEIGHBOURS FLIP');
  }

  List<int> _cross(int i) => [
        i,
        if (i >= n) i - n,
        if (i < n * n - n) i + n,
        if (i % n > 0) i - 1,
        if (i % n < n - 1) i + 1,
      ];

  // Solvable by construction: k random presses on a dark board.
  void _level() {
    level++;
    k = min(level + 2, 20);
    budget = moves = k * 2 + 3;
    clearing = false;
    do {
      on.fillRange(0, n * n, false);
      for (final c in (List.generate(n * n, (i) => i)..shuffle(rng)).take(k)) {
        for (final j in _cross(c)) {
          on[j] = !on[j];
        }
      }
    } while (!on.contains(true));
    for (var i = 0; i < n * n; i++) {
      due[i] = time + .3 + rng.nextDouble() * .4;
    }
    if (level == 2) ctl.hint('TURN EVERY LIGHT OFF');
    if (level > 2) ctl.hint('LEVEL $level: $budget MOVES');
  }

  void _press(int i) {
    if (clearing || ctl.over || endAt > 0) return;
    for (final j in _cross(i)) {
      on[j] = !on[j];
      due[j] = time + (j == i ? 0 : .06);
    }
    moves--;
    tapAt = time;
    ctl.tap();
    if (!on.contains(true)) {
      clearing = true;
      clearAt = time;
      final perfect = budget - moves <= k;
      streak = perfect ? streak + 1 : 0;
      mascot.hop(32);
      final mid = Offset(cols / 2, y0 + bw / 2);
      ctl.add(level * 5 + moves, at: mid, color: C.blue);
      ctl.popText(mid - const Offset(0, 10), perfect ? 'PERFECT!' : 'CLEAR!', C.blue);
      if (streak >= 2) ctl.add(streak, at: mid + const Offset(0, 10), color: C.blue);
      ctl.flash(C.blue, .12);
      ctl.bump();
    } else if (moves == 0) {
      mascot.no();
      endAt = time + .45; // let the last flip land
    } else if (moves == 2) {
      ctl.hint('2 MOVES LEFT');
    }
  }

  @override
  void update(double dt) {
    for (var i = 0; i < n * n; i++) {
      if (time >= due[i]) f[i].target = on[i] ? 1 : 0;
      f[i].step(dt);
    }
    mascot.step(dt);
    if (endAt > 0 && time >= endAt) ctl.end();
    if (clearing && time - clearAt > 1.3) _level();
  }

  Sprite _mood() {
    if (ctl.over || endAt > 0) return face('shut', 'o');
    if (clearing) return face('up', 'grin');
    if (moves <= 2) return face('wide', 'o');
    if (time - tapAt < .3) return face('dot', 'open');
    return ctl.player;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (c) {
          final gx = c.dx - x0 - gap / 2, gy = c.dy - y0 - gap / 2;
          if (gx < 0 || gy < 0) return;
          final cx = gx ~/ (ts + gap), cy = gy ~/ (ts + gap);
          if (cx < n && cy < n) _press(cy * n + cx);
        },
        paint: (p) {
          rows = p.rows;
          final top = max(14.0, (rows - bw - 26) / 2);
          y0 = top + 26;
          // header: mascot, level, moves + budget bar
          mascot.draw(p, _mood(), x0 + 6, top + 19, 1.25);
          p.text('LEVEL $level', x0 + 18, top + 4, size: 3);
          final low = moves <= 2 && (time * 3).floor().isEven;
          p.text('MOVES $moves', x0 + 18, top + 10, size: 3, color: low ? C.white : C.orange);
          if (streak >= 2) p.text('STREAK $streak', x0 + 55, top + 10, size: 3, color: C.blue);
          p.rect(x0, top + 21, bw, 1, C.line);
          p.rect(x0, top + 21, bw * moves / budget, 1, low ? C.white : C.orange);
          // board
          p.rect(x0, y0, bw, bw, C.ink2);
          for (var i = 0; i < n * n; i++) {
            final cx = i % n, cy = i ~/ n;
            final x = x0 + gap + cx * (ts + gap), y = y0 + gap + cy * (ts + gap);
            final a = f[i].x, lit = a > .5;
            final ws = cos(pi * a).abs(), lift = 1 + .12 * sin(pi * a.clamp(0.0, 1.0));
            final w = ts * ws * lift, hh = ts * lift, l = x + (ts - w) / 2, t = y + (ts - hh) / 2;
            if (lit) {
              p.rect(l, t, w, hh, C.orange);
              p.rect(l + ws, t + 1, 3 * ws, 1, C.white);
            } else {
              final d = time - clearAt - (cx + cy) * .05;
              p.rect(l, t, w, hh, clearing && d > 0 && d < .35 ? C.blue : C.line);
            }
          }
        },
      );
}
