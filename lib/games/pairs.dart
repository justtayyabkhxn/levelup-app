import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'puzzle_bits.dart';

const _back = ['ooooooo', 'ooooooo', 'oowowoo', 'ooowooo', 'oowowoo', 'ooowooo', 'oowowoo', 'ooooooo', 'ooooooo', 'ooooooo'];
const _front = ['wwwwwww', 'wwwwwww', 'wowwwow', 'wwwwwww', 'wwwwwww', 'wowwwow', 'wwoooww', 'wwwwwww', 'wwwwwww', 'wwwwwww'];
const _blank = '................';

/// Two 7x10 cards side by side, padded to 16x16.
List<String> _cards(List<String> a, List<String> b, [String sparkle = _blank]) => [
      sparkle, _blank, _blank,
      for (var r = 0; r < 10; r++) '.${a[r]}.${b[r]}',
      _blank, _blank, sparkle,
    ];

final pairsIcon = Sprite.art([
  _cards(_back, _back),
  _cards(_front, _back),
  _cards(_front, _front, '.b....b.....b...'),
]);

/// Memory: flip two cards, find every matching face before time runs out.
class PairsGame extends GameWidget {
  const PairsGame(super.ctl, {super.key});
  @override
  State<PairsGame> createState() => _PairsState();
}

class _PairsState extends LoopState<PairsGame> {
  // 96 cols: 17-cell cards on a 21-cell pitch, 80-cell board
  static const cols = 96, gc = 4, cw = 17.0, px = 21.0, bw = gc * px - 4, x0 = (cols - bw) / 2;
  static const never = 1e9;
  int level = 0, gr = 3, combo = 0, first = -1, second = -1, matched = 0;
  List<int> faceId = [], st = []; // st: 0 down, 1 up, 2 matched
  List<double> due = [], wobDue = [];
  // f: flip angle (0 back, 1 face), b: build-in scale, pop: match pop, wob: mismatch wobble
  List<Spring> f = [], b = [], pop = [], wob = [];
  final mascot = Mascot();
  bool preview = true, clearing = false;
  double rows = 160, y0 = 30, pitchY = 26, limit = 30, left = 30;
  double previewEnd = 0, backAt = -1, clearAt = -9, happyAt = -9, endAt = -1;

  @override
  void initState() {
    super.initState();
    _level();
  }

  void _level() {
    level++;
    gr = min(level + 2, 5);
    final m = gc * gr, pairs = m ~/ 2;
    final ids = (List.generate(36, (i) => i)..shuffle(rng)).take(pairs).toList();
    faceId = [...ids, ...ids]..shuffle(rng);
    st = List.filled(m, 1);
    due = [for (var i = 0; i < m; i++) time + .4 + i * .04];
    wobDue = List.filled(m, never);
    f = [for (var i = 0; i < m; i++) Spring(0, k: 260, d: 20)];
    b = [for (var i = 0; i < m; i++) Spring(0, k: 380, d: 22)];
    pop = [for (var i = 0; i < m; i++) Spring(1, k: 420, d: 16)];
    wob = [for (var i = 0; i < m; i++) Spring(0, k: 520, d: 9)];
    previewEnd = time + 1.8 + pairs * .1;
    preview = true;
    clearing = false;
    first = second = -1;
    backAt = -1;
    matched = 0;
    limit = left = max(pairs * 2.5, pairs * 4.0 + 8 - level * 2);
    ctl.hint(level == 1 ? 'REMEMBER THE FACES' : 'MORE CARDS: ${gc}X$gr');
  }

  @override
  void update(double dt) {
    for (var i = 0; i < st.length; i++) {
      final start = time >= due[i];
      // cards land just before they flip, and fold away after a clear
      if (time >= due[i] - .4) b[i].target = clearing && time - clearAt > .9 ? 0 : 1;
      if (start) f[i].target = st[i] != 0 ? 1 : 0;
      if (time >= wobDue[i]) {
        wob[i].kick(40);
        wobDue[i] = never;
      }
      f[i].step(dt);
      b[i].step(dt);
      pop[i].step(dt);
      wob[i].step(dt);
    }
    mascot.step(dt);
    if (endAt > 0) {
      if (time >= endAt) ctl.end();
      return;
    }
    if (preview && time >= previewEnd) {
      preview = false;
      for (var i = 0; i < st.length; i++) {
        st[i] = 0;
        due[i] = time + i * .03;
      }
      if (level == 1) ctl.hint('TAP TWO CARDS TO MATCH');
    }
    if (backAt > 0 && time >= backAt) {
      for (final j in [first, second]) {
        st[j] = 0;
        due[j] = time;
      }
      first = second = -1;
      backAt = -1;
    }
    if (clearing) {
      if (time - clearAt > 1.4) _level();
      return;
    }
    if (!preview) {
      left -= dt;
      if (left <= 0) {
        left = 0;
        mascot.no();
        for (var i = 0; i < st.length; i++) {
          if (st[i] == 0) {
            st[i] = 1;
            due[i] = time + i * .02;
          }
        }
        endAt = time + .7; // show where everything was, then end
      }
    }
  }

  Offset _center(int i) => Offset(x0 + i % gc * px + cw / 2, y0 + i ~/ gc * pitchY + (pitchY - 4) / 2);

  void _tap(Offset c) {
    if (preview || clearing || backAt > 0 || endAt > 0 || ctl.over) return;
    final gx = c.dx - x0 + 2, gy = c.dy - y0 + 2;
    if (gx < 0 || gy < 0) return;
    final cx = gx ~/ px, cy = (gy / pitchY).floor();
    if (cx >= gc || cy >= gr) return;
    final i = cy * gc + cx;
    if (st[i] != 0) return;
    st[i] = 1;
    due[i] = time;
    ctl.tap();
    if (first < 0) {
      first = i;
      return;
    }
    second = i;
    if (faceId[first] == faceId[i]) {
      final col = combo > 0 ? C.blue : C.orange;
      for (final j in [first, i]) {
        st[j] = 2;
        pop[j].kick(7);
        ctl.burst(_center(j), color: col, count: 6);
      }
      ctl.add(1 + combo, at: (_center(first) + _center(i)) / 2, color: col);
      combo++;
      if (combo >= 2) ctl.popText(_center(i) - const Offset(0, 10), 'COMBO x$combo', C.blue);
      ctl.bump();
      happyAt = time;
      mascot.hop(combo >= 2 ? 30 : 24);
      matched += 2;
      first = second = -1;
      if (matched == st.length) _clear();
    } else {
      combo = 0;
      backAt = time + .6;
      wobDue[first] = wobDue[i] = time + .22;
      mascot.no();
      ctl.hit();
    }
  }

  void _clear() {
    clearing = true;
    clearAt = time;
    mascot.hop(32);
    final mid = Offset(cols / 2, y0 + gr * pitchY / 2);
    ctl.add(2 + (left / limit * 5).round(), at: mid, color: C.blue);
    ctl.popText(mid - const Offset(0, 10), 'CLEAR!', C.blue);
    ctl.flash(C.blue, .12);
  }

  /// Sprite with independent x/y pixel scale, centred (for card flips).
  void _spriteXY(Px p, Sprite s, double cx, double cy, double sx, double sy, Color c) {
    final l = cx - s.w * sx / 2, t = cy - s.h * sy / 2;
    for (final q in s.frames.first) {
      p.rect(l + q.$1 * sx, t + q.$2 * sy, sx, sy, c);
    }
  }

  Sprite _mood() {
    if (ctl.over || endAt > 0) return face('shut', 'o');
    if (clearing || time - happyAt < .6) return face('up', 'grin');
    if (backAt > 0) return face('dot', 'frown');
    if (!preview && left < 5) return face('wide', 'o');
    return ctl.player;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: _tap,
        paint: (p) {
          rows = p.rows;
          pitchY = min(28.0, (rows - 46) / gr);
          final ch = pitchY - 4, bh = gr * pitchY - 4;
          final top = max(14.0, (rows - bh - 26) / 2);
          y0 = top + 26;
          // header: mascot, level, combo, timer bar
          mascot.draw(p, _mood(), x0 + 6, top + 18, 1.25);
          p.text('LEVEL $level', x0 + 18, top + 4, size: 3);
          if (combo >= 2) p.text('COMBO x$combo', x0 + 18, top + 10, size: 3, color: C.blue);
          final frac = preview ? 1.0 : left / limit;
          final warn = !preview && left < 5 && (time * 3).floor().isEven;
          p.rect(x0, top + 21, bw, 1, C.line);
          p.rect(x0, top + 21, bw * frac, 1, warn ? C.white : C.orange);
          // cards
          for (var i = 0; i < st.length; i++) {
            final s = b[i].x * pop[i].x;
            if (s <= .02) continue;
            final a = f[i].x, ws = cos(pi * a).abs();
            final lift = 1 + .1 * sin(pi * a.clamp(0.0, 1.0));
            final c = _center(i) + Offset(wob[i].x * .6, 0);
            final w = cw * ws * s * lift, h = ch * s * lift;
            if (a > .5) {
              p.rect(c.dx - w / 2, c.dy - h / 2, w, h, C.white);
              final fs = min(1.3, (ch - 6) / 9) * s * lift;
              _spriteXY(p, faceAt(faceId[i]), c.dx, c.dy, fs * ws, fs, st[i] == 2 ? C.blue : C.orange);
            } else {
              p.rect(c.dx - w / 2, c.dy - h / 2, w, h, C.orange);
              final u = s * lift;
              p.rect(c.dx - ws * u / 2, c.dy - 2.5 * u, ws * u, 5 * u, C.white);
              p.rect(c.dx - 2.5 * ws * u, c.dy - u / 2, 5 * ws * u, u, C.white);
            }
          }
        },
      );
}
