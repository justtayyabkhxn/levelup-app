import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'puzzle_bits.dart';

const _gap = '................';
final slideIcon = Sprite.art([
  for (final bottom in const ['.oooo......oooo.', '.oooo...oooo....', '.oooo.oooo......'])
    [
      _gap, '.oooo.oooo.oooo.', '.owwo.oooo.owwo.', '.owwo.oooo.owwo.', '.oooo.oooo.oooo.',
      _gap, '.oooo.oooo.oooo.', '.oooo.oooo.oooo.', '.oooo.oooo.oooo.', '.oooo.oooo.oooo.',
      _gap, bottom, bottom.replaceAll('oooo', 'owwo'), bottom, bottom, _gap,
    ],
]);

/// 24x24 pictures: 0 big face, 1 sunset with a smiling sun, 2 robot.
List<P> _pic(int kind, bool grin) {
  final g = List.generate(24, (_) => List.filled(24, C.orange));
  void fill(int x0, int y0, int x1, int y1, Color c) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        g[y][x] = c;
      }
    }
  }

  switch (kind) {
    case 0:
      fill(0, 0, 24, 5, C.ink);
      for (final (x, y) in const [(3, 1), (4, 1), (9, 2), (15, 1), (20, 2), (21, 2)]) {
        g[y][x] = C.white;
      }
      fill(0, 5, 1, 24, C.ink);
      fill(23, 5, 24, 24, C.ink);
      fill(5, 8, 9, 13, C.white);
      fill(15, 8, 19, 13, C.white);
      fill(7, 10, 9, 13, C.ink);
      fill(15, 10, 17, 13, C.ink);
      fill(3, 15, 5, 16, C.white);
      fill(19, 15, 21, 16, C.white);
      if (grin) {
        fill(6, 16, 18, 21, C.ink);
        fill(7, 17, 17, 19, C.white);
      } else {
        fill(6, 16, 8, 18, C.ink);
        fill(16, 16, 18, 18, C.ink);
        fill(8, 18, 16, 20, C.ink);
      }
      fill(0, 23, 24, 24, C.ink);
    case 1:
      fill(0, 0, 24, 18, C.ink);
      for (final (x, y) in const [(2, 2), (6, 5), (10, 1), (21, 3), (3, 11), (22, 13), (8, 9)]) {
        g[y][x] = C.white;
      }
      for (var y = 2; y < 13; y++) {
        for (var x = 11; x < 22; x++) {
          if ((x - 16) * (x - 16) + (y - 7) * (y - 7) <= 25) g[y][x] = C.orange;
        }
      }
      g[6][14] = g[6][18] = C.ink;
      if (grin) {
        fill(14, 8, 19, 10, C.ink);
        fill(15, 8, 18, 9, C.white);
      } else {
        g[8][14] = g[8][18] = C.ink;
        fill(15, 9, 18, 10, C.ink);
      }
      for (var y = 9; y < 18; y++) {
        final half = y - 9;
        fill(max(0, 6 - half), y, min(24, 7 + half), y + 1, C.white);
      }
      fill(0, 18, 24, 24, C.orange);
      for (var x = 0; x < 24; x += 4) {
        fill(x, 20, x + 2, 21, C.ink);
        fill(x + 2, 22, x + 4, 23, C.ink);
      }
    default:
      fill(0, 0, 24, 24, C.ink);
      for (var y = 2; y < 24; y += 6) {
        for (var x = 2; x < 24; x += 6) {
          g[y][x] = C.orange;
        }
      }
      fill(11, 2, 13, 5, C.white);
      fill(10, 0, 14, 2, C.orange);
      fill(4, 5, 20, 21, C.orange);
      fill(2, 11, 4, 16, C.white);
      fill(20, 11, 22, 16, C.white);
      fill(7, 8, 11, 12, C.white);
      fill(13, 8, 17, 12, C.white);
      fill(8, 9, 10, 11, C.ink);
      fill(14, 9, 16, 11, C.ink);
      fill(7, 14, 17, grin ? 19 : 17, C.white);
      for (var x = 8; x < 17; x += 2) {
        fill(x, 14, x + 1, grin ? 19 : 17, C.ink);
      }
  }
  return [
    for (var y = 0; y < 24; y++)
      for (var x = 0; x < 24; x++) (x, y, g[y][x])
  ];
}

/// Slide tiles into the hole to rebuild the picture before time runs out.
class SlideGame extends GameWidget {
  const SlideGame(super.ctl, {super.key});
  @override
  State<SlideGame> createState() => _SlideState();
}

class _SlideState extends LoopState<SlideGame> {
  // 112 cols, picture pixels are 3 cells, 2-cell gaps: an 80-cell board
  static const cols = 112, ps = 3.0, gap = 2.0, preview = 1.2;
  int round = 0, n = 3, hole = 8, phase = 0; // 0 preview, 1 play, 2 solved
  List<int> board = [];
  List<double> due = [];
  List<Spring> sx = [], sy = [], nudge = [];
  final hsc = Spring(1, k: 380, d: 20); // the missing piece
  final bs = Spring(0, k: 300, d: 22); // whole-board build in / fold away
  final mascot = Mascot();
  List<P> full = [];
  List<List<P>> pieces = [], grins = [];
  double rows = 180, y0 = 30, phaseAt = 0, limit = 50, left = 50;

  @override
  void initState() {
    super.initState();
    _start();
    ctl.hint('REMEMBER THE PICTURE');
  }

  double get _ts => 24 / n * ps;
  double get _bw => n * _ts + (n + 1) * gap;
  double get _x0 => (cols - _bw) / 2;

  List<List<P>> _slice(List<P> pic) {
    final s = 24 ~/ n;
    final out = List.generate(n * n, (_) => <P>[]);
    for (final q in pic) {
      out[q.$2 ~/ s * n + q.$1 ~/ s].add((q.$1 % s, q.$2 % s, q.$3));
    }
    return out;
  }

  List<int> _adj(int pos) => [
        if (pos % n > 0) pos - 1,
        if (pos % n < n - 1) pos + 1,
        if (pos >= n) pos - n,
        if (pos < n * n - n) pos + n,
      ];

  bool _solved() {
    for (var i = 0; i < board.length; i++) {
      if (board[i] != i) return false;
    }
    return true;
  }

  void _start() {
    n = round < 3 ? 3 : 4;
    final kind = round % 3;
    full = _pic(kind, false);
    pieces = _slice(full);
    grins = _slice(_pic(kind, true));
    final m = n * n;
    board = List.generate(m, (i) => i);
    hole = m - 1;
    var last = -1;
    final steps = n == 3 ? 24 + round * 6 : 50 + round * 4;
    do {
      for (var k = 0; k < steps; k++) {
        final opts = _adj(hole).where((q) => q != last).toList();
        final pick = opts[rng.nextInt(opts.length)];
        board[hole] = board[pick];
        board[pick] = m - 1;
        last = hole;
        hole = pick;
      }
    } while (_solved());
    // every piece sits at home for the preview, then springs to its shuffled spot
    sx = [for (var i = 0; i < m; i++) Spring((i % n).toDouble(), k: 700, d: 42)];
    sy = [for (var i = 0; i < m; i++) Spring((i ~/ n).toDouble(), k: 700, d: 42)];
    nudge = [for (var i = 0; i < m; i++) Spring(0, k: 520, d: 9)];
    due = [for (var i = 0; i < m; i++) time + preview + rng.nextDouble() * .2];
    hsc
      ..x = 1
      ..target = 1;
    bs
      ..x = 0
      ..target = 1;
    limit = left = n == 3 ? max(25.0, 50 - round * 4.0) : max(45.0, 90 - (round - 3) * 5.0);
    phase = 0;
    phaseAt = time;
    if (round == 3) ctl.hint('NOW 4X4: MORE PIECES');
  }

  @override
  void update(double dt) {
    for (var pos = 0; pos < board.length; pos++) {
      final piece = board[pos];
      if (time >= due[piece]) {
        sx[piece].target = (pos % n).toDouble();
        sy[piece].target = (pos ~/ n).toDouble();
      }
    }
    for (var i = 0; i < board.length; i++) {
      sx[i].step(dt);
      sy[i].step(dt);
      nudge[i].step(dt);
    }
    hsc.step(dt);
    bs.step(dt);
    mascot.step(dt);
    if (phase == 0) {
      if (time - phaseAt > preview - .1) hsc.target = 0;
      if (time - phaseAt > preview + .4) {
        phase = 1;
        if (round == 0) ctl.hint('TAP A TILE NEXT TO THE GAP');
      }
    }
    if (phase == 1) {
      left -= dt;
      if (left <= 0) {
        left = 0;
        mascot.no();
        ctl.end();
      }
    }
    if (phase == 2) {
      if (time - phaseAt > 1.5) bs.target = 0;
      if (time - phaseAt > 1.9) {
        round++;
        _start();
      }
    }
  }

  Offset _cell(double cx, double cy) => Offset(_x0 + gap + cx * (_ts + gap), y0 + gap + cy * (_ts + gap));

  void _tap(Offset c) {
    if (phase != 1 || ctl.over) return;
    final gx = c.dx - _x0 - gap / 2, gy = c.dy - y0 - gap / 2;
    if (gx < 0 || gy < 0) return;
    final cx = (gx / (_ts + gap)).floor(), cy = (gy / (_ts + gap)).floor();
    if (cx >= n || cy >= n) return;
    final pos = cy * n + cx, piece = board[pos];
    if (pos == hole) return;
    if (!_adj(hole).contains(pos)) {
      nudge[piece].kick(30);
      return;
    }
    due[piece] = 0;
    board[hole] = piece;
    board[pos] = n * n - 1;
    hole = pos;
    ctl.tap();
    if (!_solved()) return;
    phase = 2;
    phaseAt = time;
    hsc.target = 1;
    mascot.hop(32);
    final mid = Offset(cols / 2, y0 + _bw / 2);
    final bonus = (left / limit * 10).ceil();
    ctl.add(10 + bonus, at: mid, color: C.blue);
    ctl.popText(mid - const Offset(0, 10), 'SOLVED!', C.blue);
    ctl.flash(C.blue, .12);
    ctl.bump();
  }

  /// One piece, scaled by [s] around its centre.
  void _piece(Px p, List<P> px, Offset at, double s) {
    if (s <= .02) return;
    final ts = _ts, k = ps * s, o = ts * (1 - s) / 2;
    for (final q in px) {
      p.rect(at.dx + o + q.$1 * k, at.dy + o + q.$2 * k, k, k, q.$3);
    }
  }

  Sprite _mood() {
    if (ctl.over) return face('shut', 'o');
    if (phase == 2) return face('up', 'grin');
    if (phase == 1 && left < 6) return face('wide', 'o');
    return ctl.player;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: _tap,
        paint: (p) {
          rows = p.rows;
          final bw = _bw, x0 = _x0;
          final top = max(16.0, (rows - bw - 34) / 2);
          y0 = top + 28;
          // header: mascot, round, target thumbnail
          mascot.draw(p, _mood(), x0 + 7, top + 22, 1.5);
          p.text('ROUND ${round + 1}', cols / 2, top + 8, size: 3.5, center: true);
          final tx = x0 + bw - 18;
          for (final q in full) {
            p.rect(tx + q.$1 * .75, top + 4 + q.$2 * .75, .75, .75, q.$3);
          }
          // board
          final s = bs.x;
          p.rectScaled(x0, y0, bw, bw, s, C.ink2);
          final set = phase == 2 ? grins : pieces;
          final holePiece = n * n - 1;
          for (var i = 0; i < n * n; i++) {
            if (i == holePiece) continue;
            _piece(p, set[i], _cell(sx[i].x + nudge[i].x * .03, sy[i].x), s);
          }
          _piece(p, set[holePiece], _cell((n - 1).toDouble(), (n - 1).toDouble()), s * hsc.x);
          // countdown bar
          final by = y0 + bw + 3, frac = left / limit;
          final warn = left < 6 && (time * 3).floor().isEven;
          p.rect(x0, by, bw, 1.5, C.line);
          p.rect(x0, by, bw * frac, 1.5, warn ? C.white : C.orange);
        },
      );
}
