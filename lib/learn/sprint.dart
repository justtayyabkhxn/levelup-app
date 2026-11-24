import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

final _check = Sprite.rows(
    ['........w', '.......ww', '......ww.', 'w....ww..', 'ww..ww...', '.wwww....', '..ww.....']);
final _cross = Sprite.rows(['ww...ww', 'www.www', '.wwwww.', '..www..', '.wwwww.', 'www.www', 'ww...ww']);

/// Is the statement right or wrong? Answer before the bar runs out.
/// The Sums mechanic, driven by true/false rounds.
class SprintGame extends GameWidget {
  final List<SprintRound> rounds;
  const SprintGame(super.ctl, this.rounds, {super.key});
  @override
  State<SprintGame> createState() => _SprintState();
}

class _SprintState extends LoopState<SprintGame> {
  static const cols = 48, cardY = 18.0, cardH = 13.0, cardW = 40.0;
  double rows = 0, by = 50, limit = 6, left = 6, bar = 1, react = 0;
  int q = 0;
  int verdict = 0; // 1 right, -1 wrong
  bool leaving = false;
  late final int n = runLength(widget.rounds);
  SprintRound get cur => widget.rounds[q];
  bool get truth => cur.truth;
  final card = Spring(56, k: 260, d: 22); // card x offset: slides with a soft overshoot
  final press = [Spring(0, k: 500, d: 30), Spring(0, k: 500, d: 30)];
  final squash = Spring(1, k: 520, d: 20);

  @override
  void initState() {
    super.initState();
    ctl.hint('IS IT RIGHT?');
    newQuestion();
  }

  void newQuestion() {
    limit = timeLimit(6 - 3.5 * min(q, 20) / 20, cur, cur.prompt); // 6s down to 2.5s, more when hard or long
    left = limit;
    verdict = 0;
    leaving = false;
    card
      ..x = 56
      ..v = -60
      ..target = 0;
  }

  @override
  void update(double dt) {
    react = max(0, react - dt);
    card.step(dt);
    press[0].step(dt);
    press[1].step(dt);
    squash.step(dt);
    bar = approach(bar, left / limit, 14, dt);
    if (leaving) {
      if (card.x < -cols) {
        if (q + 1 >= n) return ctl.end(); // q stays on the last round: it is still painted
        q++;
        newQuestion();
      }
      return;
    }
    if (card.x < 8) left -= dt; // clock starts once the card is readable
    if (left <= 0) {
      left = 0;
      miss();
    }
  }

  void miss() {
    verdict = -1;
    react = 1;
    ctl.answer(cur.qs, false, at: const Offset(24, cardY + cardH + 8)); // missNote shows it
    ctl.end(delayMs: 1400); // leave the answer + explanation on screen
  }

  void answer(bool said) {
    if (ctl.over || leaving || rows == 0) return;
    press[said ? 0 : 1].x = 1;
    if (said != truth) return miss();
    const at = Offset(24, cardY + cardH / 2);
    ctl.answer(cur.qs, true, at: at);
    if (ctl.streak % 3 == 0) ctl.popText(at - const Offset(0, 6), 'STREAK ${ctl.streak}', C.blue);
    squash.x = 1.3;
    react = .5;
    verdict = 1;
    leaving = true;
    card
      ..target = -cols * 1.5
      ..kick(-40);
  }

  void down(Offset c) {
    if (c.dy >= by - 2) answer(c.dx < cols / 2);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
        ctl: ctl,
        cols: cols,
        onDown: down,
        paint: (p) {
          rows = p.rows;
          by = max(cardY + cardH + 8, rows - 22);

          // time bar
          p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
          final blink = bar < .3 && (time * 6).floor().isEven;
          p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);

          // mascot
          final frac = left / limit;
          final mascot = ctl.over
              ? face('shut', 'o')
              : (react > 0 && verdict == 1)
                  ? face('up', 'grin')
                  : (!leaving && frac < .6)
                      ? face('side', 'flat')
                      : ctl.player;
          final sq = squash.x;
          p.spriteFoot(mascot, 24, 12, scale: 6 / 9, sx: 1 / sq, sy: sq);
          if (ctl.streak >= 2) {
            p.text('STREAK ${ctl.streak}', 24, 13.5, size: 1.5, color: C.blue, center: true);
          }

          // prompt card
          final cx = 4 + card.x;
          final (bg, fg) =
              switch (verdict) { 1 => (C.blue, C.white), -1 => (C.orange, C.ink), _ => (C.white, C.ink) };
          p.rect(cx + .6, cardY + .6, cardW, cardH, verdict == 1 ? C.white : C.orange);
          p.rect(cx, cardY, cardW, cardH, bg);
          fitText(p, cur.prompt, cx + 1.5, cardY + .8, cardW - 3, cardH - 1.6,
              maxSize: cur.prompt.length < 16 ? 4.5 : 3, color: fg);
          if (ctl.over && verdict == -1) {
            missNote(p, truth ? 'TRUE' : 'FALSE', cur.explanation, cardY + cardH + 1.5, by - cardY - cardH - 3);
          }

          // RIGHT / WRONG buttons
          for (var i = 0; i < 2; i++) {
            final bx = 4 + i * 21.0, d = press[i].x * .8, col = i == 0 ? C.blue : C.orange;
            p.rect(bx + .8, by + .8, 19, 18, C.white);
            p.rect(bx + d, by + d, 19, 18, col);
            p.spriteC(i == 0 ? _check : _cross, bx + d + 9.5, by + d + 7.5, scale: .9);
            p.text(i == 0 ? 'RIGHT' : 'WRONG', bx + d + 9.5, by + d + 12.5, size: 1.6, center: true);
          }
        },
      );
}
