import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final trailIcon = Sprite.art([
  [
    '................', '................', '.............b..', '............bbb.',
    '.............b..', '................', '................', '................',
    '..........oooo..', '..oooooooooowo..', '..oooooooooooo..', '..........oooo..',
    '................', '................', '................', '................',
  ],
  [
    '................', '..........b..b..', '............b...', '................',
    '..........oooo..', '..........owow..', '..........oooo..', '..........oooo..',
    '...........oo...', '....ooooooooo...', '....ooooooooo...', '................',
    '................', '................', '................', '................',
  ],
]);

/// Snake on a fine grid. Grid-stepped, rendered smoothly between steps; the
/// head squashes into each turn on a spring.
class TrailGame extends GameWidget {
  const TrailGame(super.ctl, {super.key});
  @override
  State<TrailGame> createState() => _TrailState();
}

class _TrailState extends LoopState<TrailGame> {
  static const cols = 24, gw = 22;
  static const ox = 1.0, oy = 4.0;
  double rows = 0, acc = -.8, step = .13, react = 0, lastEat = -9, foodT = 0;
  int gh = 0, grow = 0, combo = 0, food = 0; // food: 0 coin, 1 star
  bool sawStar = false, sawChain = false;
  var body = <Point<int>>[], prev = <Point<int>>[];
  var dir = const Point(1, 0);
  Point<int>? queued;
  var foodAt = const Point(0, 0);
  final squash = Spring(1, k: 380, d: 18); // head: <1 squashed along travel
  final gulp = Spring(1, k: 300, d: 14); // head size pop on eat

  @override
  void initState() {
    super.initState();
    ctl.hint('SWIPE TO STEER');
  }

  Offset center(Point<int> g) => Offset(ox + g.x + .5, oy + g.y + .5);

  void init() {
    gh = max(12, rows.floor() - oy.toInt() - 2);
    final y = gh ~/ 2;
    body = [Point(5, y), Point(4, y), Point(3, y), Point(2, y)];
    prev = List.of(body);
    spawn();
  }

  void spawn() {
    for (var i = 0; i < 800; i++) {
      final p = Point(rng.nextInt(gw), rng.nextInt(gh));
      if (!body.contains(p)) {
        foodAt = p;
        break;
      }
    }
    food = rng.nextInt(5) == 0 ? 1 : 0;
    foodT = 0;
    if (food == 1 && !sawStar) {
      sawStar = true;
      ctl.hint('BLUE STAR = +3');
    }
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    if (body.isEmpty) init();
    foodT += dt;
    react = max(0, react - dt);
    squash.step(dt);
    gulp.step(dt);
    acc += dt;
    if (acc < step) return;
    acc -= step;
    if (queued != null) {
      dir = queued!;
      queued = null;
      squash.x = .7; // lean into the turn
    }
    final h = body.first, n = Point(h.x + dir.x, h.y + dir.y);
    final solid = grow > 0 ? body : body.sublist(0, body.length - 1);
    if (n.x < 0 || n.y < 0 || n.x >= gw || n.y >= gh || solid.contains(n)) {
      prev = List.of(body);
      squash.x = .5;
      ctl.burst(center(h), count: 10);
      ctl.hit();
      ctl.end();
      return;
    }
    prev = List.of(body);
    body.insert(0, n);
    if (grow > 0) {
      grow--;
    } else {
      body.removeLast();
    }
    if (n == foodAt) eat(n);
  }

  void eat(Point<int> n) {
    final c = center(n);
    combo = time - lastEat < 2 ? combo + 1 : 0;
    lastEat = time;
    final pts = (food == 1 ? 3 : 1) + combo;
    ctl.add(pts, at: c, color: combo > 0 || food == 1 ? C.blue : C.orange);
    if (combo > 0) {
      ctl.popText(c - const Offset(0, 2.5), 'CHAIN x${combo + 1}', C.blue);
      if (!sawChain) {
        sawChain = true;
        ctl.hint('EAT FAST TO CHAIN');
      }
    }
    ctl.bump();
    grow += food == 1 ? 2 : 1;
    step = max(.055, step * .97);
    react = .45;
    gulp.x = 1.45;
    spawn();
  }

  void swipe(int dx, int dy) {
    if (ctl.over) return;
    final d = Point(dx, dy);
    if (d == dir || (d.x == -dir.x && d.y == -dir.y)) return;
    queued = d;
    ctl.tap();
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onSwipe: swipe,
        paint: (p) {
          rows = p.rows;
          if (body.isEmpty) return;
          final t = ctl.over ? 1.0 : (acc / step).clamp(0.0, 1.0);
          p.box(ox - .3, oy - .3, gw + .6, gh + .6, C.orange, .3);
          // chain window
          final since = time - lastEat;
          if (since < 2 && !ctl.over) p.rect(ox, oy - 1.3, gw * (1 - since / 2), .4, C.blue);
          if (combo > 0) p.text('CHAIN ${combo + 1}', cols / 2, .6, size: 1.2, color: C.blue, center: true);
          // sparkle
          final fc = center(foodAt), bob = sin(foodT * 5) * .1, s = backOut(min(1, foodT * 4));
          if (food == 1) {
            p.spriteC(starArt, fc.dx, fc.dy + bob, scale: s * 1.2 / 7);
          } else {
            p.spriteC(coinArt, fc.dx, fc.dy + bob, scale: s / 7, frame: (time * 8).floor());
          }
          // body: each segment spans from its moving position to its target cell
          (double, double) at(int i) {
            final a = i < prev.length ? prev[i] : body[i], b = body[i];
            return (ox + a.x + (b.x - a.x) * t, oy + a.y + (b.y - a.y) * t);
          }

          for (var i = body.length - 1; i >= 1; i--) {
            final (x, y) = at(i);
            final b = body[i];
            final x0 = min(x, ox + b.x), y0 = min(y, oy + b.y);
            final x1 = max(x, ox + b.x) + 1, y1 = max(y, oy + b.y) + 1;
            p.rect(x0 + .12, y0 + .12, x1 - x0 - .24, y1 - y0 - .24, C.orange);
            if (i.isEven) p.rect(x + .3, y + .3, .25, .2, C.white);
          }
          var (hx, hy) = at(0);
          if (ctl.over) {
            hx += dir.x * .2;
            hy += dir.y * .2;
          }
          // squash along the direction of travel, bulge across it
          final sq = squash.x, along = sq, across = 1 / sq;
          final sx = dir.x != 0 ? along : across, sy = dir.x != 0 ? across : along;
          final hs = 1.5 * gulp.x;
          p.rect(hx + .5 - hs * sx / 2, hy + .5 - hs * sy / 2, hs * sx, hs * sy, C.ink);
          final f = ctl.over
              ? face('shut', 'o')
              : react > 0
                  ? face('up', 'grin')
                  : ctl.player;
          p.spriteC(f, hx + .5, hy + .5, scale: hs / 9, sx: sx, sy: sy);
        },
      );
}
