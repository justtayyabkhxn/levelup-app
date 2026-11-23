import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final whackIcon = Sprite.art([
  [
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '.....oooooo.....',
    '.....owoowo.....', '.....oooooo.....', 'www..wwwwww..www', '................',
  ],
  [
    '................', '................', '................', '..........bbbb..',
    '..........bbbb..', '............b...', '............b...', '................',
    '.....oooooo.....', '.....owoowo.....', '.....oooooo.....', '.....owwwwo.....',
    '.....oooooo.....', '.....oooooo.....', 'www..wwwwww..www', '................',
  ],
  [
    '................', '................', '................', '................',
    '................', '................', '........b.......', '........b.......',
    '......bbbb......', '......bbbb......', '..b..........b..', '....oooooooo....',
    '....owwoowwo....', '....oooooooo....', 'www..wwwwww..www', '................',
  ],
]);

class _Hole {
  int kind = 0; // 0 empty, 1 happy, 2 grumpy, 3 golden
  double t = 0, life = 1;
  bool hit = false, hiding = false;
  Sprite s = face('up', 'grin');
  final rise = Spring(0, k: 320, d: 17); // 0 hidden .. 1 fully up
  final sq = Spring(1, k: 420, d: 14); // >1 tall, <1 flat

  bool get tappable => kind != 0 && !hit && !hiding && rise.x > .35;
}

/// Whack-a-mole: faces rise on springs. Tap happy ones, never the grumpy
/// white ones. 3 strikes.
class WhackGame extends GameWidget {
  const WhackGame(super.ctl, {super.key});
  @override
  State<WhackGame> createState() => _WhackState();
}

class _WhackState extends LoopState<WhackGame> {
  static const cols = 24, fsz = 4.0; // face size in cells
  static final happyFaces = [face('up', 'grin'), face('dot', 'smile'), face('wink', 'grin'), face('up', 'smile')];
  final holes = List.generate(12, (_) => _Hole());
  double rows = 0, spawnT = .8, joy = 0, ouch = 0;
  int strikes = 0, hits = 0, streak = 0;
  bool sawGold = false, sawGrump = false;
  final me = Spring(1, k: 400, d: 16);

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP THE HAPPY FACES');
  }

  double sp() => ((rows - 14) / 4).clamp(6.0, 10.0);
  double hx(int i) => 4.0 + (i % 3) * 8;
  double hy(int i) => 8.0 + (i ~/ 3 + 1) * sp();

  void strike(int i) {
    strikes++;
    streak = 0;
    ouch = .6;
    me.x = .7;
    ctl.hit();
    ctl.shake(4);
    ctl.popText(Offset(hx(i), hy(i) - fsz - 1), strikes >= 3 ? 'OUT' : 'STRIKE', C.white);
    if (strikes >= 3) ctl.end();
  }

  void pop() {
    final free = [for (var i = 0; i < 12; i++) if (holes[i].kind == 0) i];
    if (free.isEmpty) return;
    final h = holes[free[rng.nextInt(free.length)]], roll = rng.nextDouble();
    h
      ..kind = roll < .06 ? 3 : roll < .3 ? 2 : 1
      ..t = 0
      ..hit = false
      ..hiding = false
      ..life = max(.6, 1.35 - hits * .015) * (h.kind == 3 ? .8 : 1);
    h.rise
      ..x = 0
      ..v = 0
      ..target = 1;
    h.sq.x = 1.35; // stretch as it shoots up
    h.s = switch (h.kind) {
      3 => face('up', 'grin', C.blue),
      2 => face('dot', 'frown', C.white),
      _ => happyFaces[rng.nextInt(happyFaces.length)],
    };
    if (h.kind == 3 && !sawGold) {
      sawGold = true;
      ctl.hint('BLUE FACE = 5 POINTS');
    } else if (h.kind == 2 && !sawGrump) {
      sawGrump = true;
      ctl.hint('NEVER TAP WHITE FACES');
    }
  }

  @override
  void update(double dt) {
    if (rows == 0) return;
    joy = max(0, joy - dt);
    ouch = max(0, ouch - dt);
    me.step(dt);
    spawnT -= dt;
    if (spawnT <= 0) {
      pop();
      if (hits > 15 && rng.nextInt(3) == 0) pop();
      spawnT = max(.34, .95 - hits * .015);
    }
    for (var i = 0; i < 12; i++) {
      final h = holes[i];
      if (h.kind == 0) continue;
      h.t += dt;
      h.rise.step(dt);
      h.sq.step(dt);
      if (!h.hit && !h.hiding && h.t >= h.life) {
        h.hiding = true;
        h.rise.target = 0;
        h.sq.x = .85;
        if (h.kind == 1) {
          strike(i);
          if (ctl.over) return;
        }
      }
      if ((h.hit || h.hiding) && h.rise.x < .03 && h.rise.v <= 0) h.kind = 0;
    }
  }

  void down(Offset c) {
    if (ctl.over) return;
    for (var i = 0; i < 12; i++) {
      final h = holes[i];
      if ((c.dx - hx(i)).abs() > 3.8 || c.dy < hy(i) - fsz - 2 || c.dy > hy(i) + 1.5) continue;
      if (!h.tappable) return;
      h.hit = true;
      h.sq.x = .4; // squish
      h.rise.target = 0;
      h.rise.v = -2;
      final at = Offset(hx(i), hy(i) - fsz / 2);
      switch (h.kind) {
        case 2:
          strike(i);
        case 3:
          hits++;
          streak++;
          joy = .5;
          me.x = 1.3;
          ctl.add(5, at: at, color: C.blue);
          ctl.popText(at + const Offset(0, -3), 'GOLDEN', C.blue);
          ctl.bump();
        default:
          hits++;
          streak++;
          joy = .35;
          me.x = 1.2;
          ctl.add(1 + streak ~/ 5, at: at, color: streak >= 5 ? C.blue : C.orange);
          if (streak % 5 == 0) ctl.popText(at + const Offset(0, -3), 'STREAK $streak', C.blue);
          ctl.bump();
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: down,
        paint: (p) {
          rows = p.rows;
          for (var i = 0; i < 3; i++) {
            p.sprite(heartArt, 1 + i * 2.4, 1.2, scale: 1.8 / 7, opacity: i < 3 - strikes ? 1 : .2);
          }
          final f = ctl.over
              ? face('shut', 'o')
              : ouch > 0
                  ? face('shut', 'frown')
                  : joy > 0
                      ? face('up', 'grin')
                      : ctl.player;
          p.spriteFoot(f, cols / 2, 4.2, scale: 3 / 9, sx: 1 / me.x, sy: me.x);
          if (streak >= 5) p.text('x$streak', cols - 2.0, 1.2, size: 1.4, color: C.blue, center: true);
          if (rows == 0) return;
          for (var i = 0; i < 12; i++) {
            final h = holes[i], x = hx(i), y = hy(i);
            if (h.kind != 0) {
              final sq = h.sq.x.clamp(.3, 1.8);
              p.spriteFoot(h.s, x, y + (1 - h.rise.x) * (fsz + .6),
                  scale: fsz / 9, sx: 1 / sq, sy: sq, opacity: h.hit ? .75 : 1);
              p.rect(x - 3.6, y + .6, 7.2, fsz * 1.8, C.ink); // hole hides what is below the lip
            }
            p.rect(x - 3, y, 6, .6, h.kind == 3 && !h.hit ? C.blue : C.orange);
            p.rect(x - 3, y, 6, .2, C.white);
          }
        },
      );
}
