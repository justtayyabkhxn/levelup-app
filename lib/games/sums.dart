import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';

final sumsIcon = Sprite.art([
  [
    '................', '..oo............', '..oo.....oooooo.', 'oooooo..........',
    'oooooo..........', '..oo.....oooooo.', '..oo............', '................',
    '............bb..', '...........bb...', '....bb....bb....', '.....bb..bb.....',
    '......bbbb......', '.......bb.......', '................', '................',
  ],
  [
    '................', '..oo............', '..oo.....oooooo.', 'oooooo..........',
    'oooooo..........', '..oo.....oooooo.', '..oo............', '................',
    '................', '.....ww..ww.....', '......wwww......', '.......ww.......',
    '......wwww......', '.....ww..ww.....', '................', '................',
  ],
]);

final _check = Sprite.rows(
    ['........w', '.......ww', '......ww.', 'w....ww..', 'ww..ww...', '.wwww....', '..ww.....']);
final _cross = Sprite.rows(['ww...ww', 'www.www', '.wwwww.', '..www..', '.wwwww.', 'www.www', 'ww...ww']);

/// Is the equation right or wrong? Answer before the bar runs out.
class SumsGame extends GameWidget {
  const SumsGame(super.ctl, {super.key});
  @override
  State<SumsGame> createState() => _SumsState();
}

class _SumsState extends LoopState<SumsGame> {
  static const cols = 48, cardY = 18.0, cardH = 13.0, cardW = 40.0;
  double rows = 0, by = 50, limit = 4, left = 4, bar = 1, react = 0;
  int q = 0, streak = 0, real = 0;
  int verdict = 0; // 1 right, -1 wrong
  bool truth = true, leaving = false;
  String eq = '';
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
    if (q == 5) ctl.hint('BIGGER NUMBERS');
    if (q == 12) ctl.hint('NOW WITH MINUS');
    if (q == 20) ctl.hint('NOW WITH TIMES');
    final kind = q < 12 ? 0 : q < 20 ? rng.nextInt(2) : rng.nextInt(3);
    int a, b;
    String op;
    if (kind == 0) {
      final hi = q < 5 ? 9 : q < 12 ? 20 : 50;
      a = 1 + rng.nextInt(hi);
      b = 1 + rng.nextInt(hi);
      real = a + b;
      op = '+';
    } else if (kind == 1) {
      a = 5 + rng.nextInt(q < 25 ? 30 : 60);
      b = 1 + rng.nextInt(a);
      real = a - b;
      op = '-';
    } else {
      final hi = q < 30 ? 9 : 12;
      a = 2 + rng.nextInt(hi - 1);
      b = 2 + rng.nextInt(hi - 1);
      real = a * b;
      op = 'x';
    }
    truth = rng.nextBool();
    var shown = real;
    if (!truth) {
      final offs = kind == 2 ? [a, -a, b, -b, 1, -1] : [1, -1, 2, -2, 10, -10];
      while (shown < 0 || shown == real) {
        shown = real + offs[rng.nextInt(offs.length)];
      }
    }
    eq = '$a $op $b = $shown';
    limit = max(1.6, 4.4 - q * .09);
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
        q++;
        newQuestion();
      }
      return;
    }
    if (card.x < 8) left -= dt; // clock starts once the card is readable
    if (left <= 0) {
      left = 0;
      verdict = -1;
      ctl.end();
    }
  }

  void answer(bool said) {
    if (ctl.over || leaving || rows == 0) return;
    press[said ? 0 : 1].x = 1;
    if (said != truth) {
      verdict = -1;
      react = 1;
      ctl.hit();
      ctl.end();
      return;
    }
    streak++;
    var pts = 1;
    const at = Offset(24, cardY + cardH / 2);
    if (streak % 5 == 0) {
      pts += streak ~/ 5;
      ctl.popText(at - const Offset(0, 6), 'STREAK $streak', C.blue);
    }
    ctl.add(pts, at: at, color: streak >= 5 ? C.blue : C.orange);
    ctl.bump();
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
          if (streak >= 2) p.text('STREAK $streak', 24, 13.5, size: 1.5, color: C.blue, center: true);

          // equation card
          final cx = 4 + card.x;
          final (bg, fg) = switch (verdict) { 1 => (C.blue, C.white), -1 => (C.orange, C.ink), _ => (C.white, C.ink) };
          p.rect(cx + .6, cardY + .6, cardW, cardH, verdict == 1 ? C.white : C.orange);
          p.rect(cx, cardY, cardW, cardH, bg);
          final size = min(4.5, 34 / (eq.length * .8));
          p.text(eq, cx + cardW / 2, cardY + cardH / 2 - size * .6, size: size, color: fg, center: true);
          if (ctl.over) {
            p.text(truth ? 'IT WAS RIGHT' : 'IT WAS WRONG: $real', 24, cardY + cardH + 2,
                size: 1.6, color: C.orange, center: true);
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
