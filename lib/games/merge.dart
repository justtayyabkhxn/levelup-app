import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'puzzle_bits.dart';

const _blank = '................';
const _apart = ['ooooo......ooooo', 'owowo......owowo', 'owwwo......owwwo', 'oowoo......oowoo', 'ooooo......ooooo'];
const _close = ['...oooooooooo...', '...owowoowowo...', '...owwwoowwwo...', '...oowoooowoo...', '...oooooooooo...'];
final mergeIcon = Sprite.art([
  [_blank, _blank, _blank, _blank, _blank, ..._apart, _blank, _blank, _blank, _blank, _blank, _blank],
  [_blank, _blank, _blank, _blank, _blank, ..._close, _blank, _blank, _blank, _blank, _blank, _blank],
  [
    _blank, '..b..........b..', _blank, '....oooooooo....',
    '....oooooooo....', '....ooowwooo....', '....owwwwwwo....', '....oowwwwoo....',
    '....oowwwwoo....', '....owwoowwo....', '....oooooooo....', _blank,
    _blank, '.b............b.', _blank, _blank,
  ],
]);

/// The picture ladder, tier 1 (dot) to tier 11 (big face). Drawn tinted.
final mergeTiers = [
  for (final r in const [
    ['........', '........', '...oo...', '..oooo..', '..oooo..', '...oo...', '........', '........'],
    ['........', '.oo..oo.', 'oooooooo', 'oooooooo', '.oooooo.', '..oooo..', '...oo...', '........'],
    ['....ooo.', '...ooo..', '..ooo...', '.oooooo.', '...ooo..', '..ooo...', '.ooo....', '.o......'],
    ['..oooo..', '.oooooo.', '.oooooo.', '.oooooo.', '..oooo..', '...oo...', '..oooo..', '...oo...'],
    ['...oo...', '...oo...', 'oooooooo', '.oooooo.', '..oooo..', '.oooooo.', '.oo..oo.', 'o......o'],
    ['.oooooo.', 'oo.oo.oo', 'oooooooo', '.oooooo.', '..oooo..', '...oo...', '........', '........'],
    ['........', 'o..oo..o', 'oo.oo.oo', 'oooooooo', 'oooooooo', 'oooooooo', '........', 'oooooooo'],
    ['...oo...', '..oooo..', '..o..o..', '..oooo..', '..oooo..', '.oooooo.', 'oo.oo.oo', 'o..oo..o'],
    ['..oooo..', '.ooo....', 'ooo.....', 'ooo.....', 'ooo.....', 'ooo.....', '.ooo....', '..oooo..'],
    ['o..oo..o', '.o....o.', '..oooo..', 'o.oooo.o', 'o.oooo.o', '..oooo..', '.o....o.', 'o..oo..o'],
    ['oooooooo', 'o......o', 'o.o..o.o', 'o......o', 'o.o..o.o', 'o..oo..o', 'o......o', 'oooooooo'],
  ])
    Sprite.rows(r)
];

/// Slides one line toward index 0, 2048 style. 0 = empty, n = tier n; tiers at
/// [maxTier] no longer merge. Returns the new line and, per source index, the
/// index its tile lands on (-1 where the source was empty).
(List<int>, List<int>) mergeRow(List<int> row, [int maxTier = 11]) {
  final out = List.filled(row.length, 0), dest = List.filled(row.length, -1);
  var w = 0;
  var open = false; // can the last placed tile still absorb one?
  for (var i = 0; i < row.length; i++) {
    final v = row[i];
    if (v == 0) continue;
    if (open && out[w - 1] == v && v < maxTier) {
      out[w - 1]++;
      dest[i] = w - 1;
      open = false;
    } else {
      out[w] = v;
      dest[i] = w++;
      open = true;
    }
  }
  return (out, dest);
}

const _tierNames = ['DOT', 'HEART', 'BOLT', 'BULB', 'STAR', 'GEM', 'CROWN', 'ROCKET', 'MOON', 'SUN', 'BIG FACE'];

class _Tile {
  int x, y, lv, show; // show = tier drawn until the slide lands
  final Spring px, py, scale = Spring(0, k: 380, d: 20);
  double due; // build-in starts here
  bool gone = false; // swallowed by a merge; removed once it lands
  _Tile(this.x, this.y, this.lv, this.due)
      : show = lv,
        px = Spring(x.toDouble(), k: 900, d: 46),
        py = Spring(y.toDouble(), k: 900, d: 46);
  bool get landed => (px.x - x).abs() < .1 && (py.x - y).abs() < .1;
}

/// Swipe to slide; equal pictures merge into the next tier.
class MergeGame extends GameWidget {
  const MergeGame(super.ctl, {super.key});
  @override
  State<MergeGame> createState() => _MergeState();
}

class _MergeState extends LoopState<MergeGame> {
  // 96 cols: 15-cell tiles, 4-cell gaps, 80-cell board with 8-cell margins
  static const cols = 96, n = 4, ts = 15.0, gap = 4.0, bw = n * ts + (n + 1) * gap, bx = (cols - bw) / 2;
  final tiles = <_Tile>[];
  final mascot = Mascot();
  double rows = 160, y0 = 30, happyAt = -9, endAt = -1;
  int best = 1, streak = 0;

  @override
  void initState() {
    super.initState();
    _spawn(.2);
    _spawn(.35);
    ctl.hint('SWIPE TO SLIDE ALL TILES');
  }

  @override
  void update(double dt) {
    for (final t in tiles) {
      if (time >= t.due) t.scale.target = 1;
      t.px.target = t.x.toDouble();
      t.py.target = t.y.toDouble();
      t.px.step(dt);
      t.py.step(dt);
      t.scale.step(dt);
      if (t.show != t.lv && t.landed) {
        t.show = t.lv;
        t.scale.kick(9); // merge pop
      }
    }
    tiles.removeWhere((t) => t.gone && t.landed);
    mascot.step(dt);
    if (endAt > 0 && time >= endAt) ctl.end();
  }

  List<List<_Tile?>> _grid() {
    final g = List.generate(n, (_) => List<_Tile?>.filled(n, null));
    for (final t in tiles) {
      if (!t.gone) g[t.y][t.x] = t;
    }
    return g;
  }

  void _spawn(double delay) {
    final g = _grid();
    final free = [
      for (var y = 0; y < n; y++)
        for (var x = 0; x < n; x++)
          if (g[y][x] == null) (x, y)
    ];
    if (free.isEmpty) return;
    final c = free[rng.nextInt(free.length)];
    final lv = rng.nextDouble() < .1 ? 2 : 1;
    tiles.add(_Tile(c.$1, c.$2, lv, time + delay));
    best = max(best, lv);
  }

  bool _canMove() {
    final g = _grid();
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final t = g[y][x];
        if (t == null) return true;
        if (t.lv >= mergeTiers.length) continue;
        if (x + 1 < n && g[y][x + 1]?.lv == t.lv) return true;
        if (y + 1 < n && g[y + 1][x]?.lv == t.lv) return true;
      }
    }
    return false;
  }

  Offset _center(int x, int y) => Offset(bx + gap + x * (ts + gap) + ts / 2, y0 + gap + y * (ts + gap) + ts / 2);

  void _swipe(int dx, int dy) {
    if (ctl.over || endAt > 0) return;
    tiles.removeWhere((t) => t.gone);
    final g = _grid();
    var moved = false;
    final merged = <_Tile>[];
    for (var line = 0; line < n; line++) {
      final cells = [
        for (var i = 0; i < n; i++) dx != 0 ? (dx < 0 ? i : n - 1 - i, line) : (line, dy < 0 ? i : n - 1 - i)
      ];
      final src = [for (final c in cells) g[c.$2][c.$1]];
      final (out, dest) = mergeRow([for (final t in src) t?.lv ?? 0], mergeTiers.length);
      final first = List<_Tile?>.filled(n, null);
      for (var i = 0; i < n; i++) {
        final t = src[i];
        if (t == null) continue;
        final j = dest[i];
        if (j != i) moved = true;
        t
          ..x = cells[j].$1
          ..y = cells[j].$2
          ..show = t.lv;
        final f = first[j];
        if (f == null) {
          first[j] = t;
        } else {
          t.gone = true;
          f.lv = out[j];
          merged.add(f);
        }
      }
    }
    if (!moved) {
      mascot.no();
      return;
    }
    ctl.tap();
    streak = merged.isEmpty ? 0 : streak + 1;
    for (final t in merged) {
      final at = _center(t.x, t.y);
      ctl.add((t.lv - 1) * 2, at: at, color: streak >= 3 ? C.blue : C.orange);
      if (t.lv > best) {
        best = t.lv;
        ctl.popText(at - const Offset(0, 8), 'NEW!', C.blue);
        ctl.hint('NEW PICTURE: ${_tierNames[t.lv - 1]}');
      }
    }
    if (merged.isNotEmpty) {
      happyAt = time;
      mascot.hop(merged.length >= 2 ? 32 : 24);
      ctl.bump();
    }
    if (merged.length >= 2) {
      final mid = Offset(cols / 2, y0 + bw / 2);
      ctl.add(merged.length - 1, at: mid, color: C.blue);
      ctl.popText(mid - const Offset(0, 8), 'COMBO x${merged.length}', C.blue);
    }
    _spawn(.12);
    if (!_canMove()) {
      endAt = time + .5; // let the last tile land first
      mascot.no();
    }
  }

  void _tile(Px p, int lv, double cx, double cy, double size) {
    final bg = lv >= mergeTiers.length ? C.blue : lv >= 7 ? C.white : C.orange;
    final fg = bg == C.white ? C.orange : C.white;
    p.rect(cx - size / 2, cy - size / 2, size, size, bg);
    final k = size / ts;
    p.spriteC(mergeTiers[lv - 1], cx, cy + .5 * k, scale: k, tint: fg);
    if (k > .6) drawDigits(p, lv, cx - size / 2 + 1.2 * k, cy - size / 2 + 1.2 * k, .5 * k, fg);
  }

  Sprite _mood(int free) {
    if (ctl.over || endAt > 0) return face('shut', 'o');
    if (time - happyAt < .6) return face('up', 'grin');
    if (free <= 1) return face('wide', 'o');
    return ctl.player;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onSwipe: _swipe,
        paint: (p) {
          rows = p.rows;
          final top = max(14.0, (rows - bw - 26) / 2);
          y0 = top + 26;
          // header: mascot, best tier so far, next tier
          final free = n * n - tiles.where((t) => !t.gone).length;
          mascot.draw(p, _mood(free), bx + 6, top + 20, 1.25);
          p.text('MAX', bx + 18, top + 4, size: 3);
          _tile(p, best, bx + 24, top + 15, 10);
          if (best < mergeTiers.length) {
            p.text('NEXT', bx + 34, top + 4, size: 3, color: Colors.white38);
            p.box(bx + 35, top + 10, 10, 10, C.line, .5);
            p.spriteC(mergeTiers[best], bx + 40, top + 15, scale: .75, tint: C.line);
          }
          if (streak >= 3) p.text('STREAK $streak', bx + 52, top + 12, size: 3, color: C.blue);
          // board
          p.rect(bx, y0, bw, bw, C.ink2);
          for (var y = 0; y < n; y++) {
            for (var x = 0; x < n; x++) {
              p.rect(bx + gap + x * (ts + gap), y0 + gap + y * (ts + gap), ts, ts, C.line);
            }
          }
          for (final under in [true, false]) {
            for (final t in tiles) {
              if (t.gone != under || t.scale.x <= .02) continue;
              final cx = bx + gap + t.px.x * (ts + gap) + ts / 2, cy = y0 + gap + t.py.x * (ts + gap) + ts / 2;
              _tile(p, t.show, cx, cy, ts * t.scale.x);
            }
          }
        },
      );
}
