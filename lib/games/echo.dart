import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

/// 2x2 pads (7x7, gap 2); [lit] pad filled with [ink], others outlined.
String _echoPx(int x, int y, int lit, String ink) {
  final lx = x % 9, ly = y % 9;
  if (lx > 6 || ly > 6) return '.';
  final pad = (x ~/ 9) + (y ~/ 9) * 2;
  if (pad == lit) return (lx == 3 && ly == 3) ? 'k' : ink;
  return (lx == 0 || lx == 6 || ly == 0 || ly == 6) ? 'o' : '.';
}

final echoIcon = Sprite.art([
  for (final (lit, ink) in [(0, 'o'), (1, 'w'), (3, 'b')])
    [
      for (var y = 0; y < 16; y++) [for (var x = 0; x < 16; x++) _echoPx(x, y, lit, ink)].join()
    ]
]);

final _bolt = Sprite.rows(['....oo.', '...oo..', '..oo...', '.ooooo.', '...oo..', '..oo...', '.oo....']);
final _icons = [heartArt, starArt, _bolt, face('dot', 'smile')];
const _cols = [C.orange, C.white, C.blue, C.orange];

/// Watch the pads light up, then repeat the sequence. One step longer each round.
class EchoGame extends GameWidget {
  const EchoGame(super.ctl, {super.key});
  @override
  State<EchoGame> createState() => _EchoState();
}

class _EchoState extends LoopState<EchoGame> {
  static const cols = 48, pad = 17.0, gap = 4.0, x0 = 5.0;
  double rows = 0, y0 = 20, pt = 0, grin = 0;
  final seq = <int>[];
  final glow = [0.0, 0.0, 0.0, 0.0];
  final press = List.generate(4, (_) => Spring(1, k: 520, d: 16));
  final label = Spring(1, k: 400, d: 18);
  final squash = Spring(1, k: 520, d: 20);
  int phase = 0; // 0 watch intro, 1 playing, 2 your turn, 3 success
  int idx = 0, look = -1;

  @override
  void initState() {
    super.initState();
    ctl.hint('WATCH THEN REPEAT');
    seq.add(rng.nextInt(4));
  }

  double get step => max(.2, .55 - seq.length * .025);

  void setPhase(int ph) {
    phase = ph;
    pt = 0;
    idx = 0;
    label.x = .5;
    if (ph == 2 && seq.length == 1) ctl.hint('TAP THE SAME ORDER');
    if (ph == 0 && seq.length == 6) ctl.hint('FASTER NOW');
  }

  void light(int i, {bool tapped = false}) {
    glow[i] = 1;
    look = i;
    press[i].x = tapped ? .86 : 1.1; // tap presses in, playback pops out
    ctl.tap();
  }

  Offset padC(int i) => Offset(x0 + pad / 2 + (i % 2) * (pad + gap), y0 + pad / 2 + (i ~/ 2) * (pad + gap));

  @override
  void update(double dt) {
    pt += dt;
    grin = max(0, grin - dt);
    for (var i = 0; i < 4; i++) {
      glow[i] = approach(glow[i], 0, 5, dt);
      press[i].step(dt);
    }
    label.step(dt);
    squash.step(dt);
    switch (phase) {
      case 0:
        if (pt > .9) setPhase(1);
      case 1:
        final per = step * 1.45;
        if (idx < seq.length && pt >= idx * per) {
          light(seq[idx]);
          idx++;
        } else if (idx >= seq.length && pt >= (idx - 1) * per + step + .15) {
          setPhase(2);
        }
      case 3:
        if (pt > .7) {
          seq.add(rng.nextInt(4));
          setPhase(0);
        }
    }
  }

  void down(Offset c) {
    if (ctl.over || phase != 2 || rows == 0) return;
    final px = ((c.dx - x0 + gap / 2) / (pad + gap)).floor(), py = ((c.dy - y0 + gap / 2) / (pad + gap)).floor();
    if (px < 0 || py < 0 || px > 1 || py > 1) return;
    final i = py * 2 + px;
    light(i, tapped: true);
    if (i != seq[idx]) {
      ctl.hit();
      ctl.end();
      return;
    }
    idx++;
    if (idx < seq.length) return;
    final n = seq.length, at = Offset(24, y0 + pad + gap / 2);
    ctl.add(1, at: at, color: n % 5 == 0 ? C.blue : C.orange);
    if (n % 5 == 0) ctl.popText(at - const Offset(0, 6), 'STREAK $n', C.blue);
    ctl.bump();
    squash.x = 1.3;
    grin = .8;
    phase = 3;
    pt = 0;
    label.x = .5;
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: down,
        paint: (p) {
          rows = p.rows;
          y0 = max(16.0, ((rows - 2 * pad - gap) / 2).floorToDouble());

          // header
          final (text, lc) = ctl.over
              ? ('OOPS', C.orange)
              : switch (phase) { 2 => ('YOUR TURN', C.orange), 3 => ('NICE', C.blue), _ => ('WATCH', C.white) };
          final k = label.x.clamp(.1, 2.0);
          p.text(text, 24, y0 - 9 + (1 - k) * 2, size: 3 * k, color: lc, center: true);
          p.text('ROUND ${seq.length}', 24, y0 - 4, size: 1.4, color: C.white.withValues(alpha: .7), center: true);

          // pads
          for (var i = 0; i < 4; i++) {
            var g = glow[i];
            if (ctl.over && idx < seq.length && i == seq[idx]) g = (time * 4).floor().isEven ? 1 : 0;
            final s = press[i].x, sz = pad * s, col = _cols[i];
            final c = padC(i), bx = c.dx - sz / 2, by = c.dy - sz / 2;
            final lit = g > .3;
            Color ic;
            if (i == 3) {
              p.box(bx, by, sz, sz, lit ? C.orange : C.orange.withValues(alpha: .55), lit ? 1.5 : .6);
              ic = lit ? C.white : C.orange.withValues(alpha: .6);
            } else {
              p.rect(bx, by, sz, sz, col.withValues(alpha: .1 + .9 * g));
              if (!lit) p.box(bx, by, sz, sz, col.withValues(alpha: .6), .6);
              ic = lit ? C.ink : col;
            }
            p.spriteC(_icons[i], c.dx, c.dy, scale: (i == 3 ? .7 : .9) * s, tint: ic);
          }

          // the watcher in the middle
          final fc = Offset(24, y0 + pad + gap / 2);
          p.rect(fc.dx - 4.5, fc.dy - 4.5, 9, 9, C.ink);
          p.box(fc.dx - 4.5, fc.dy - 4.5, 9, 9, phase == 3 ? C.blue : C.orange, .5);
          final mascot = ctl.over
              ? face('shut', 'o')
              : (phase == 3 || grin > 0)
                  ? face('up', 'grin')
                  : (phase <= 1 && look >= 0)
                      ? face(look % 2 == 1 ? 'side' : 'dot', 'o')
                      : ctl.player;
          final sq = squash.x;
          p.spriteC(mascot, fc.dx, fc.dy, scale: 6 / 9, sx: 1 / sq, sy: sq);

          // progress dots
          for (var j = 0; j < seq.length; j++) {
            final row = min(16, seq.length - (j ~/ 16) * 16);
            final x = 24 - (row * 2 - 1) / 2 + (j % 16) * 2, y = y0 + 2 * pad + gap + 4 + (j ~/ 16) * 2;
            final done = phase == 3 || (phase == 2 && j < idx);
            p.rect(x, y, 1, 1, done ? (phase == 3 ? C.blue : C.orange) : C.white.withValues(alpha: .25));
          }
        },
      );
}
