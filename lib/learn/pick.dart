import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Prompt card + four option tiles. 10s per question (down to 5s), 3 hearts.
class PickGame extends GameWidget {
  final List<QuizRound> rounds;
  const PickGame(super.ctl, this.rounds, {super.key});
  @override
  State<PickGame> createState() => _PickState();
}

class _PickState extends LoopState<PickGame> {
  static const cols = 48, cardY = 7.0, cardH = 16.0, tileW = 19.0, tileH = 14.0;
  double rows = 0, limit = 10, left = 10, bar = 1, hold = 0, since = 0;
  int q = 0, lives = 3, chosen = -2; // -2 none yet, -1 timed out
  late final int n = runLength(widget.rounds);
  QuizRound get cur => widget.rounds[q];
  List<String> get opts => cur.options;
  int get rightIdx => opts.indexOf(cur.answer);
  final pop = [for (var i = 0; i < 4; i++) Spring(0, k: 380, d: 20)];
  final cardPop = Spring(0, k: 380, d: 22);
  final bob = Spring(0, k: 420, d: 14);

  double get gridY => max(cardY + cardH + 3, rows - 33);
  Offset tilePos(int i) => Offset(4.0 + (i % 2) * 21, gridY + (i ~/ 2) * 16.5);

  @override
  void initState() {
    super.initState();
    ctl.hint('PICK THE RIGHT ONE');
    newQuestion();
  }

  void newQuestion() {
    limit = timeLimit(10 - 5 * min(q, 20) / 20, cur, cur.prompt); // 10s down to 5s, more when hard or long
    left = limit;
    chosen = -2;
    since = 0;
    for (final s in pop) {
      s.x = 0;
      s.target = 0;
    }
    cardPop
      ..x = 0
      ..target = 1;
  }

  @override
  void update(double dt) {
    since += dt;
    cardPop.step(dt);
    bob.step(dt);
    for (var i = 0; i < 4; i++) {
      if (since > .12 + i * .07) pop[i].target = 1;
      pop[i].step(dt);
    }
    bar = approach(bar, left / limit, 14, dt);
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        if (q + 1 >= n) return ctl.end(); // q stays on the last round: it is still painted
        q++;
        newQuestion();
      }
      return;
    }
    left -= dt;
    if (left <= 0) {
      left = 0;
      choose(-1);
    }
  }

  void choose(int i) {
    if (ctl.over || hold > 0 || rows == 0) return;
    chosen = i;
    final ok = i >= 0 && opts[i] == cur.answer;
    ctl.answer(cur.qs, ok, at: Offset(24, cardY + cardH + 2), reveal: cur.answer);
    if (ok) {
      pop[i].kick(14);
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
      final t = tilePos(i);
      if (c.dx >= t.dx && c.dx < t.dx + tileW + 1 && c.dy >= t.dy && c.dy < t.dy + tileH + 1) {
        return choose(i);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: down,
        paint: (p) {
          rows = p.rows;
          // time bar
          p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
          final blink = bar < .3 && hold <= 0 && (time * 6).floor().isEven;
          p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
          hearts(p, lives, 3, 4, 4);
          final mascot = ctl.over && lives <= 0
              ? face('shut', 'o')
              : hold > 0 && chosen >= 0 && opts[chosen] == cur.answer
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
          final cardCol = hold > 0 || ctl.over
              ? (chosen >= 0 && opts[chosen] == cur.answer ? C.blue : C.orange)
              : C.white;
          p.rectScaled(4.6, cardY + .6, 40, cardH, cs, C.orange);
          p.rectScaled(4, cardY, 40, cardH, cs, cardCol);
          if (cs > .8) {
            fitText(p, cur.prompt, 5.5, cardY + .8, 37, cardH - 1.6,
                maxSize: 3.4, color: cardCol == C.white || cardCol == C.orange ? C.ink : C.white);
          }

          // option tiles
          final showRight = hold > 0 || ctl.over;
          for (var i = 0; i < opts.length && i < 4; i++) {
            final t = tilePos(i), s = pop[i].x.clamp(0.0, 1.35);
            final isRight = i == rightIdx;
            final col = showRight && chosen != -2 && isRight
                ? C.blue
                : showRight && i == chosen
                    ? C.orange
                    : C.white;
            final fg = col == C.blue ? C.white : C.ink;
            p.rectScaled(t.dx + .7, t.dy + .7, tileW, tileH, s, col == C.white ? C.orange : C.white);
            p.rectScaled(t.dx, t.dy, tileW, tileH, s, col);
            if (s > .8) fitText(p, opts[i], t.dx + 1, t.dy + .5, tileW - 2, tileH - 1, maxSize: 2.6, color: fg);
          }
          if (showRight && chosen != -2 && opts.isNotEmpty && !(chosen >= 0 && opts[chosen] == cur.answer)) {
            final y = cardY + cardH + 1.5;
            missNote(p, cur.answer, cur.explanation, y, gridY - y - 1);
          }
        },
      );
}
