import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'puzzle_bits.dart';

final sweepIcon = Sprite.art([
  [
    'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', '................',
    'ooo.ooo.ooo.ooo.', 'ooo.ooo.owo.ooo.', 'ooo.ooo.ooo.ooo.', '................',
    'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', '................',
    'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', '................',
  ],
  [
    '........ooo.ooo.', '........ooo.ooo.', '........ooo.ooo.', '................',
    '.w...w..ooo.ooo.', 'ww..ww..owo.ooo.', '.w...w..ooo.ooo.', '................',
    '........ooo.ooo.', '.w...w..ooo.ooo.', 'ww..ww..ooo.ooo.', '.w...w..........',
    'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', 'ooo.ooo.ooo.ooo.', '................',
  ],
]);

final _bomb = Sprite.rows(['..o..', '.ooo.', 'ooooo', 'ooooo', '.ooo.']);
final _flag = Sprite.rows(['ooo..', 'oooo.', 'ooo..', 'o....', 'o....']);

/// Tap to dig, hold to flag. Clear a board for a bonus and a harder one.
class SweepGame extends GameWidget {
  const SweepGame(super.ctl, {super.key});
  @override
  State<SweepGame> createState() => _SweepState();
}

class _SweepState extends LoopState<SweepGame> {
  // 88 cols: 8-cell tiles on a 10-cell pitch (~45dp), 4-cell margins
  static const cols = 88, w = 8, h = 10, n = w * h, pitch = 10.0, ts = 8.0;
  static const bw = w * pitch - 2, bh = h * pitch - 2, x0 = (cols - bw) / 2, never = 1e9;
  final nums = List.filled(n, 0); // -1 = bomb
  final st = List.filled(n, 0); // 0 hidden, 1 open, 2 flag
  // hs: hidden tile scale (build-in, flag pop); os: open tile scale (ripple)
  final hs = [for (var i = 0; i < n; i++) Spring(0, k: 380, d: 20)];
  final os = [for (var i = 0; i < n; i++) Spring(0, k: 420, d: 22)];
  final due = List.filled(n, never), odue = List.filled(n, never);
  final chain = <(int, double)>[]; // bombs still to burst after a boom
  final mascot = Mascot();
  bool placed = false, busy = false, held = false;
  int board = 1, bombs = 12, safeLeft = 0, down = -1, boom = -1;
  double rows = 150, y0 = 30, downAt = 0, happyAt = -9, flagAt = -9, clearAt = -1, endAt = -1;

  @override
  void initState() {
    super.initState();
    _newBoard();
    ctl.hint('TAP TO DIG, HOLD TO FLAG');
  }

  void _newBoard() {
    nums.fillRange(0, n, 0);
    st.fillRange(0, n, 0);
    odue.fillRange(0, n, never);
    for (var i = 0; i < n; i++) {
      due[i] = time + .1 + (i % w + i ~/ w) * .025;
    }
    placed = false;
    busy = false;
    bombs = min(12 + (board - 1) * 3, 30);
    safeLeft = n - bombs;
    if (board > 1) ctl.hint('BOARD $board: $bombs BOMBS');
  }

  Iterable<int> _nb(int i) sync* {
    final x = i % w, y = i ~/ w;
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        final nx = x + dx, ny = y + dy;
        if ((dx != 0 || dy != 0) && nx >= 0 && ny >= 0 && nx < w && ny < h) yield ny * w + nx;
      }
    }
  }

  // Bombs go in after the first tap, never on or around it.
  void _place(int first) {
    final fx = first % w, fy = first ~/ w;
    final pool = [
      for (var i = 0; i < n; i++)
        if ((i % w - fx).abs() > 1 || (i ~/ w - fy).abs() > 1) i
    ]..shuffle(rng);
    for (final i in pool.take(bombs)) {
      nums[i] = -1;
    }
    for (var i = 0; i < n; i++) {
      if (nums[i] != -1) nums[i] = _nb(i).where((j) => nums[j] == -1).length;
    }
    placed = true;
  }

  Offset _center(int i) => Offset(x0 + (i % w) * pitch + ts / 2, y0 + (i ~/ w) * pitch + ts / 2);

  int _hit(Offset c) {
    final x = c.dx - x0 + 1, y = c.dy - y0 + 1; // the 2-cell gap splits between neighbours
    if (x < 0 || y < 0) return -1;
    final cx = x ~/ pitch, cy = y ~/ pitch;
    return cx >= w || cy >= h ? -1 : cy * w + cx;
  }

  void _reveal(int i) {
    if (busy || st[i] != 0) return;
    if (!placed) _place(i);
    if (nums[i] == -1) return _explode(i);
    // flood fill; each ring opens a beat later for the ripple
    final q = [i], d = {i: 0};
    st[i] = 1;
    odue[i] = time;
    for (var k = 0; k < q.length; k++) {
      final c = q[k];
      if (nums[c] != 0) continue;
      for (final j in _nb(c)) {
        if (st[j] != 0) continue;
        st[j] = 1;
        d[j] = d[c]! + 1;
        odue[j] = time + d[j]! * .04;
        q.add(j);
      }
    }
    final firstDig = safeLeft == n - bombs;
    safeLeft -= q.length;
    ctl.add(q.length, at: _center(i));
    ctl.tap();
    if (q.length > 8) {
      happyAt = time;
      mascot.hop();
      ctl.bump();
    }
    if (firstDig && board == 1) ctl.hint('NUMBERS COUNT BOMBS AROUND');
    if (safeLeft == 0) _clear();
  }

  void _explode(int i) {
    busy = true;
    boom = i;
    st[i] = 1;
    odue[i] = time;
    ctl.hit();
    ctl.burst(_center(i), color: C.white, count: 14);
    mascot.no();
    final bs = [for (var j = 0; j < n; j++) if (nums[j] == -1 && j != i && st[j] != 2) j]
      ..sort((a, b) => _dist(a, i).compareTo(_dist(b, i)));
    final step = bs.isEmpty ? 0.0 : min(.07, .9 / bs.length);
    for (var k = 0; k < bs.length; k++) {
      final t = time + .15 + k * step;
      st[bs[k]] = 1;
      odue[bs[k]] = t;
      chain.add((bs[k], t));
    }
    endAt = time + .5 + bs.length * step;
  }

  int _dist(int a, int b) => max((a % w - b % w).abs(), (a ~/ w - b ~/ w).abs());

  void _clear() {
    busy = true;
    clearAt = time;
    happyAt = time;
    mascot.hop(32);
    var k = 0;
    for (var j = 0; j < n; j++) {
      if (nums[j] == -1) {
        st[j] = 2;
        hs[j].x = 0;
        due[j] = time + .1 + k++ * .04;
      }
    }
    final mid = Offset(cols / 2, y0 + bh / 2);
    ctl.add(5 * board, at: mid, color: C.blue);
    ctl.popText(mid - const Offset(0, 10), 'CLEAR!', C.blue);
    ctl.flash(C.blue, .15);
    ctl.bump();
  }

  void _toggleFlag(int i) {
    if (st[i] == 1) return;
    st[i] = st[i] == 0 ? 2 : 0;
    hs[i].x = .55; // squash, springs back with a pop
    flagAt = time;
    ctl.bump();
  }

  @override
  void update(double dt) {
    for (var i = 0; i < n; i++) {
      hs[i].target = time >= due[i] ? 1 : 0;
      os[i].target = time >= odue[i] ? 1 : 0;
      hs[i].step(dt);
      os[i].step(dt);
    }
    mascot.step(dt);
    if (down >= 0 && !held && time - downAt > .35) {
      held = true;
      _toggleFlag(down);
    }
    while (chain.isNotEmpty && time >= chain.first.$2) {
      ctl.burst(_center(chain.removeAt(0).$1), count: 6);
    }
    if (endAt > 0 && time >= endAt) ctl.end();
    if (clearAt > 0 && time - clearAt > 1.5) {
      // old board folds away, then the next one builds in
      due.fillRange(0, n, never);
      odue.fillRange(0, n, never);
      if (time - clearAt > 1.85) {
        clearAt = -1;
        board++;
        _newBoard();
      }
    }
  }

  Sprite _mood() {
    if (ctl.over || boom >= 0) return face('shut', 'o');
    if (time - happyAt < .8) return face('up', 'grin');
    if (time - flagAt < .5) return face('wink', 'smile');
    if (down >= 0 && !held) return face('side', 'flat');
    return ctl.player;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (c) {
          if (busy) return;
          down = _hit(c);
          downAt = time;
          held = false;
        },
        onMove: (c) {
          if (down >= 0 && _hit(c) != down) down = -1;
        },
        onUp: (_) {
          if (down >= 0 && !held) _reveal(down);
          down = -1;
        },
        paint: (p) {
          rows = p.rows;
          final top = max(14.0, (rows - bh - 24) / 2);
          y0 = top + 24;
          // header: mascot, board number, bombs left
          mascot.draw(p, _mood(), x0 + 6, top + 18, 1.2);
          p.text('BOARD $board', x0 + 18, top + 4, size: 3);
          final flags = st.where((s) => s == 2).length;
          p.sprite(_bomb, x0 + 18, top + 11, scale: 1.2, tint: C.orange);
          drawDigits(p, max(0, bombs - flags), x0 + 26, top + 11, 1.2, C.white);
          // cells
          for (var i = 0; i < n; i++) {
            final x = x0 + (i % w) * pitch, y = y0 + (i ~/ w) * pitch;
            final o = os[i].x, hsc = hs[i].x * (1 - o).clamp(0.0, 1.0);
            if (st[i] == 2) {
              p.rectScaled(x, y, ts, ts, hs[i].x, clearAt > 0 ? C.blue : C.orange);
              p.spriteC(_flag, x + ts / 2, y + ts / 2, scale: max(0.0, hs[i].x), tint: C.white);
              continue;
            }
            // hidden part (shrinks away as the open tile grows in)
            final pressed = i == down && !held && !busy;
            if (hsc > .02) {
              p.rectScaled(x, y, ts, ts, pressed ? hsc * .88 : hsc, C.orange);
              if (hsc > .95 && !pressed) p.rect(x + .5, y + .5, 1, 1, C.white);
            }
            if (pressed) {
              final hold = ((time - downAt) / .35).clamp(0.0, 1.0);
              p.rect(x + .5, y + ts - 1.5, (ts - 1) * hold, 1, C.white);
            }
            if (o <= .02) continue;
            if (nums[i] == -1) {
              final hitCell = i == boom;
              p.rectScaled(x, y, ts, ts, o, hitCell ? C.white : C.ink2);
              p.spriteC(_bomb, x + ts / 2, y + ts / 2, scale: o, tint: hitCell ? C.ink : C.orange);
            } else {
              p.rectScaled(x, y, ts, ts, o, C.ink2);
              if (nums[i] > 0 && o > .5) {
                drawDigits(p, nums[i], x + 2.5, y + 1.5, 1, nums[i] == 1 ? C.white : C.orange);
              }
            }
          }
        },
      );
}
