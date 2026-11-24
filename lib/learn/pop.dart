import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Prompt card on top; four answer bubbles rise from the bottom at different
/// speeds. Pop the right one before it floats off the top. 3 hearts.
class PopGame extends GameWidget {
  final List<PopRound> rounds;
  const PopGame(super.ctl, this.rounds, {super.key});
  @override
  State<PopGame> createState() => PopState();
}

class PopState extends LoopState<PopGame> {
  static const cols = 48, cardY = 7.0, cardH = 14.0, bw = 10.0;

  /// Seconds the right bubble takes to float away: 8s, down to 5s by round 10.
  static double limitFor(int q) => 8 - 3 * min(q, 10) / 10;

  double rows = 0, limit = 8, bar = 1, hold = 0, since = 0;
  int q = 0, lives = 3, chosen = -2; // -2 none yet, -1 escaped
  late final int n = runLength(widget.rounds);
  PopRound get cur => widget.rounds[q];
  List<String> get opts => cur.options;
  int get rightIdx => opts.indexOf(cur.answer);
  bool get missed => chosen != -2 && chosen != rightIdx;

  /// Per bubble: rise time as a share of [limit] (the right one is exactly 1),
  /// wobble rhythm, and whether it has been popped.
  final speed = List.filled(4, 1.0), rhythm = List.filled(4, 1.0);
  final popped = List.filled(4, false);
  final wobble = [for (var i = 0; i < 4; i++) Spring(0, k: 40, d: 2)];
  final cardPop = Spring(0, k: 380, d: 22);
  final bob = Spring(0, k: 420, d: 14);

  @override
  void initState() {
    super.initState();
    ctl.hint('POP THE RIGHT ONE');
    newRound();
  }

  void newRound() {
    limit = timeLimit(limitFor(q), cur, cur.prompt);
    chosen = -2;
    since = 0;
    for (var i = 0; i < 4; i++) {
      speed[i] = i == rightIdx ? 1 : .75 + rng.nextDouble() * .5;
      rhythm[i] = 1.2 + rng.nextDouble();
      popped[i] = false;
      wobble[i]
        ..x = 0
        ..v = 0;
    }
    cardPop
      ..x = 0
      ..target = 1;
  }

  /// Bubble [i]'s centre (cells): rises from below the stage to behind the card.
  Offset bubbleCenter(int i) {
    final p = since / (limit * speed[i]);
    final y0 = rows + bw / 2, y1 = cardY + cardH - bw / 2;
    // lanes 12.27 cells apart, wobble capped at .6: neighbours (10 wide, hit
    // box 11) never overlap, and the outer ones stay on the 48-cell stage
    return Offset(5.6 + i * 36.8 / 3 + wobble[i].x.clamp(-.6, .6), y0 + (y1 - y0) * p);
  }

  /// Popped, or already floated away behind the card.
  bool gone(int i) => popped[i] || since >= limit * speed[i];

  @override
  void update(double dt) {
    cardPop.step(dt);
    bob.step(dt);
    bar = approach(bar, 1 - since / limit, 14, dt);
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        if (q + 1 >= n) return ctl.end(); // q stays on the last round: it is still painted
        q++;
        newRound();
      }
      return;
    }
    since += dt;
    for (var i = 0; i < 4; i++) {
      // the spring chases a target that swings side to side
      wobble[i]
        ..target = (since * rhythm[i] + i * .5).floor().isEven ? .5 : -.5
        ..step(dt);
    }
    if (since >= limit) choose(-1);
  }

  void choose(int i) {
    if (ctl.over || hold > 0 || rows == 0) return;
    chosen = i;
    final ok = rightIdx >= 0 && i == rightIdx; // an escape (-1) is never right
    final at = i >= 0 ? bubbleCenter(i) : Offset(24, cardY + cardH + 2);
    if (i >= 0) {
      popped[i] = true;
      ctl.burst(at, color: ok ? C.blue : C.white, count: 14);
    }
    ctl.answer(cur.qs, ok, at: at, reveal: ok ? null : cur.answer);
    if (ok) {
      bob.kick(-18);
      hold = .55;
      return;
    }
    bob.kick(22);
    if (--lives <= 0) return ctl.end(delayMs: 1400);
    hold = 1.4;
  }

  void down(Offset c) {
    for (var i = 0; i < opts.length && i < 4; i++) {
      if (gone(i)) continue;
      final b = bubbleCenter(i);
      if ((c.dx - b.dx).abs() <= bw / 2 + .5 && (c.dy - b.dy).abs() <= bw / 2 + .5) return choose(i);
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
    ctl: ctl,
    cols: cols,
    onDown: down,
    paint: (p) {
      rows = p.rows;

      // bubbles (drawn first: they float away behind the card); after a
      // miss only the right one stays, in blue
      for (var i = 0; i < opts.length && i < 4; i++) {
        if (gone(i) || (missed && i != rightIdx)) continue;
        final b = bubbleCenter(i), x = b.dx - bw / 2, y = b.dy - bw / 2;
        final col = missed ? C.blue : C.white;
        void blob(double dx, Color c) {
          p.rect(x + dx + 1, y + dx, bw - 2, bw, c);
          p.rect(x + dx, y + dx + 1, bw, bw - 2, c);
        }

        blob(.6, missed ? C.white : C.orange);
        blob(0, col);
        p.rect(x + 1.5, y + 1.5, 1, 1, missed ? C.white : C.orange); // shine
        fitText(p, opts[i], x + .8, y + 1, bw - 1.6, bw - 2, maxSize: 2.4, color: missed ? C.white : C.ink);
      }

      // top bar: time, hearts, mascot
      p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
      final blink = bar < .3 && hold <= 0 && (time * 6).floor().isEven;
      p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
      hearts(p, lives, 3, 4, 4);
      final mascot = ctl.over && lives <= 0
          ? face('shut', 'o')
          : hold > 0 && !missed
          ? face('up', 'grin')
          : hold > 0 || ctl.over
          ? face('side', 'flat')
          : ctl.player;
      p.spriteC(mascot, 41.5, 4.8 + bob.x * .15, scale: 5 / 9);
      if (ctl.streak >= 2) {
        p.text('STREAK ${ctl.streak}', 24, 4.2, size: 1.5, color: C.blue, center: true);
      }

      // prompt card
      final cs = cardPop.x.clamp(0.0, 1.3);
      final cardCol = hold > 0 || ctl.over ? (missed ? C.orange : C.blue) : C.white;
      p.rectScaled(4.6, cardY + .6, 40, cardH, cs, C.orange);
      p.rectScaled(4, cardY, 40, cardH, cs, cardCol);
      if (cs > .8) {
        fitText(
          p,
          cur.prompt,
          5.5,
          cardY + .8,
          37,
          cardH - 1.6,
          maxSize: 3.4,
          color: cardCol == C.blue ? C.white : C.ink,
        );
      }
      if (missed) missNote(p, cur.answer, cur.explanation, cardY + cardH + 1.5, 12);
    },
  );
}
