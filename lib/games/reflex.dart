import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final reflexIcon = Sprite.art([
  [
    'oooooooooooooooo', 'o..............o', 'o..............o', 'o....oooooo....o',
    'o....owoowo....o', 'o....oooooo....o', 'o....oowwoo....o', 'o....oooooo....o',
    'o..............o', 'o...o..o..o....o', 'o..............o', 'o..............o',
    'o..............o', 'o..............o', 'o..............o', 'oooooooooooooooo',
  ],
  [
    'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbwwwwwwbbbbb',
    'bbbbbwbwwbwbbbbb', 'bbbbbwwwwwwbbbbb', 'bbbbbwwbbwwbbbbb', 'bbbbbwwwwwwbbbbb',
    'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb',
    'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb', 'bbbbbbbbbbbbbbbb',
  ],
  [
    'oooooooooooooooo', 'o..............o', 'o....oooooo....o', 'o....owoowo....o',
    'o....oooooo....o', 'o....owwwwo....o', 'o....oooooo....o', 'o..............o',
    'o..............o', 'o..........w...o', 'o......b...w...o', 'o..b...b...w...o',
    'o..b...b...w.o.o', 'o..b...b...w.o.o', 'o..............o', 'oooooooooooooooo',
  ],
]);

/// 5 rounds: wait for blue, tap fast. Early tap = strike; 2 strikes ends it.
class ReflexGame extends GameWidget {
  const ReflexGame(super.ctl, {super.key});
  @override
  State<ReflexGame> createState() => _ReflexState();
}

enum _Ph { wait, go, result, early }

class _ReflexState extends LoopState<ReflexGame> {
  static const cols = 24, rounds = 5;
  final watch = Stopwatch();
  final results = <int>[];
  var ph = _Ph.wait;
  double rows = 0, pt = 0, delay = 2;
  int strikes = 0, last = 0;
  final fill = Spring(0, k: 700, d: 34); // blue cover 0..1
  final pop = Spring(0, k: 380, d: 18); // text scale per phase
  final me = Spring(1, k: 420, d: 15); // face squash
  final bar = Spring(0, k: 260, d: 18); // newest chart bar growth

  @override
  void initState() {
    super.initState();
    delay = 1 + rng.nextDouble() * 3;
    pop.target = 1;
    ctl.hint('WAIT FOR BLUE, THEN TAP');
  }

  void enter(_Ph p) {
    ph = p;
    pt = 0;
    pop
      ..x = 0
      ..v = 0
      ..target = 1;
    fill.target = p == _Ph.go ? 1 : 0;
    if (p == _Ph.wait) delay = 1 + rng.nextDouble() * 3;
  }

  void next() {
    if (ph == _Ph.result && results.length >= rounds) {
      ctl.end();
      return;
    }
    enter(_Ph.wait);
  }

  @override
  void update(double dt) {
    pt += dt;
    fill.step(dt);
    pop.step(dt);
    me.step(dt);
    bar.step(dt);
    if (ph == _Ph.wait && pt >= delay) {
      watch
        ..reset()
        ..start();
      enter(_Ph.go);
      fill.x = .15; // pops open from the centre
      me.x = 1.4;
    } else if ((ph == _Ph.result || ph == _Ph.early) && pt > 1.4) {
      next();
    }
  }

  void down() {
    if (ctl.over || rows == 0) return;
    final c = Offset(cols / 2, rows * .45);
    switch (ph) {
      case _Ph.wait:
        strikes++;
        enter(_Ph.early);
        me.x = .6;
        ctl.hit();
        ctl.shake(6);
        if (strikes >= 2) {
          ctl.end();
        } else {
          ctl.hint('WAIT FOR BLUE!');
        }
      case _Ph.go:
        last = watch.elapsedMilliseconds;
        watch.stop();
        results.add(last);
        enter(_Ph.result);
        me.x = .7;
        bar
          ..x = 0
          ..v = 0
          ..target = 1;
        final pts = max(0, (600 - last) ~/ 10);
        if (pts > 0) {
          ctl.add(pts, at: c, color: last < 250 ? C.blue : C.orange);
        }
        if (last < 220) ctl.popText(c + const Offset(0, -4), 'LIGHTNING', C.blue);
        ctl.bump();
      case _Ph.result || _Ph.early:
        if (pt > .4) next();
    }
  }

  String rating(int ms) => ms < 200
      ? 'INSANE'
      : ms < 260
          ? 'FAST'
          : ms < 350
              ? 'GOOD'
              : ms < 600
                  ? 'OK'
                  : 'SLOW';

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: (_) => down(),
        paint: (p) {
          rows = p.rows;
          final cy = rows * .3, ty = cy + 4;
          final s = max(.05, pop.x);
          p.rectScaled(0, 0, cols.toDouble(), rows, fill.x.clamp(0.0, 1.0), C.blue);
          Sprite f;
          switch (ph) {
            case _Ph.wait:
              final beat = (sin(time * 5) + 1) / 2;
              p.box(.6, .6, cols - 1.2, rows - 1.2, C.orange.withValues(alpha: .3 + beat * .5), .4);
              final dots = '.' * ((pt * 3).floor() % 4);
              p.text('WAIT$dots', cols / 2 - 3.6, ty, size: 2 * s, color: C.orange);
              f = face('wide', 'flat');
            case _Ph.go:
              p.text('TAP!', cols / 2, ty, size: 3 * s, color: C.white, center: true);
              f = face('wide', 'o', C.white);
            case _Ph.result:
              p.text('$last MS', cols / 2, ty, size: 2.4 * s, color: C.white, center: true);
              p.text(rating(last), cols / 2, ty + 3.4, size: 1.4, color: last < 260 ? C.blue : C.orange, center: true);
              f = last < 260 ? face('up', 'grin') : last < 400 ? face('dot', 'smile') : face('dot', 'flat');
            case _Ph.early:
              p.rect(0, 0, cols.toDouble(), rows, C.orange.withValues(alpha: max(0, .8 - pt * 2)));
              p.text('TOO SOON', cols / 2, ty, size: 2 * s, color: C.white, center: true);
              f = face('shut', 'frown');
          }
          if (ctl.over) f = face('shut', 'o');
          final jit = ph == _Ph.wait ? sin(time * 50) * .05 : 0.0;
          final sq = me.x.clamp(.4, 1.8);
          p.spriteFoot(f, cols / 2 + jit, cy + 2.5, scale: 5 / 9, sx: 1 / sq, sy: sq);
          // round pips + strikes
          for (var i = 0; i < rounds; i++) {
            final x = 1.5 + i * 2.2;
            if (i < results.length) {
              p.rect(x, 1.4, 1.6, 1.6, results[i] < 260 ? C.blue : C.orange);
            } else if (i == results.length && (time * 2).floor().isEven) {
              p.box(x, 1.4, 1.6, 1.6, C.white, .25);
            } else {
              p.box(x, 1.4, 1.6, 1.6, C.orange, .25);
            }
          }
          for (var i = 0; i < 2; i++) {
            p.sprite(heartArt, cols - 3.0 - i * 2.4, 1.4, scale: 1.8 / 7, opacity: i < 2 - strikes ? 1 : .2);
          }
          // ms history bar chart
          final base = rows - 2.0;
          p.rect(2, base, cols - 4.0, .25, C.white);
          for (var i = 0; i < rounds; i++) {
            final x = 3.0 + i * 3.8;
            if (i >= results.length) {
              p.rect(x, base - .6, 2.6, .35, C.orange.withValues(alpha: .3));
              continue;
            }
            final ms = results[i];
            final grow = i == results.length - 1 ? bar.x : 1.0;
            final h = max(.4, min(ms, 600) / 600 * 6) * grow;
            p.rect(x, base - h, 2.6, h, ms < 260 ? C.blue : ms < 400 ? C.orange : C.white);
            p.text('$ms', x + 1.3, base - h - 1.2, size: .8, color: C.white, center: true);
          }
        },
      );
}
