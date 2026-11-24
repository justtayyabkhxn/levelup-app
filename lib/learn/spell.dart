import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Clue on top; tap letter tiles to fill the slots, tap a filled slot to take
/// the letter back. 3 hearts, 20s per word.
class SpellGame extends GameWidget {
  final List<SpellRound> rounds;
  const SpellGame(super.ctl, this.rounds, {super.key});
  @override
  State<SpellGame> createState() => SpellState();
}

class SpellState extends LoopState<SpellGame> {
  static const cols = 48, cardY = 6.0, cardH = 15.0, perRow = 6;
  static const tw = 6.4, th = 7.0, gap = 1.2;
  double rows = 0, limit = 20, left = 20, bar = 1, hold = 0, since = 0;
  int q = 0, lives = 3;
  late final int n = runLength(widget.rounds);
  SpellRound get cur => widget.rounds[q];
  String get word => cur.answer.trim().toLowerCase();

  /// Letter tiles for this word (answer letters + 3 distractors, shuffled).
  List<String> tiles = [];
  List<bool> used = [];
  List<int?> slots = []; // slot -> tile index
  int result = 0; // 1 right, -1 wrong (during hold)
  final wobble = Spring(0, k: 380, d: 8);
  final hop = Spring(0, k: 300, d: 14);
  final pop = Spring(0, k: 380, d: 22);

  @override
  void initState() {
    super.initState();
    ctl.hint('SPELL THE WORD');
    newWord();
  }

  void newWord() {
    final w = word;
    tiles = [
      ...w.split(''),
      for (var i = 0; i < 3; i++) String.fromCharCode(97 + rng.nextInt(26)),
    ]..shuffle(rng);
    used = List.filled(tiles.length, false);
    slots = List.filled(w.length, null);
    result = 0;
    left = limit = timeLimit(20, cur, cur.clue);
    since = 0;
    pop
      ..x = 0
      ..target = 1;
  }

  double get tilesY => max(cardY + cardH + 18, rows - 28);
  Offset tileTopLeft(int i) =>
      Offset((cols - (perRow * tw + (perRow - 1) * gap)) / 2 + (i % perRow) * (tw + gap),
          tilesY + (i ~/ perRow) * (th + gap));

  /// Centre of tile [i], in cells.
  Offset tileCenter(int i) => tileTopLeft(i) + const Offset(tw / 2, th / 2);

  double get slotW => min(5.6, 40 / word.length);
  double get slotY => cardY + cardH + 5;
  double slotX(int i) => (cols - word.length * slotW) / 2 + i * slotW;

  @override
  void update(double dt) {
    since += dt;
    pop.step(dt);
    wobble.step(dt);
    hop.step(dt);
    bar = approach(bar, left / limit, 14, dt);
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        if (q + 1 >= n) return ctl.end(); // q stays on the last round: it is still painted
        q++;
        newWord();
      }
      return;
    }
    left -= dt;
    if (left <= 0) {
      left = 0;
      finish(false);
    }
  }

  void finish(bool ok) {
    result = ok ? 1 : -1;
    ctl.answer(cur.qs, ok, at: Offset(24, slotY + slotW * 1.2 + 3), reveal: cur.answer);
    if (ok) {
      hop.kick(-22);
      hold = .7;
      return;
    }
    wobble.kick(40);
    if (--lives <= 0) return ctl.end(delayMs: 1400);
    hold = 1.4;
  }

  void down(Offset c) {
    if (ctl.over || hold > 0 || rows == 0) return;
    // filled slot: take the letter back
    for (var i = 0; i < slots.length; i++) {
      final x = slotX(i);
      if (slots[i] != null && c.dx >= x && c.dx < x + slotW && c.dy >= slotY && c.dy < slotY + slotW * 1.3) {
        used[slots[i]!] = false;
        slots[i] = null;
        ctl.tap();
        return;
      }
    }
    for (var i = 0; i < tiles.length; i++) {
      final t = tileTopLeft(i);
      if (used[i] || c.dx < t.dx || c.dx >= t.dx + tw || c.dy < t.dy || c.dy >= t.dy + th) continue;
      final s = slots.indexOf(null);
      if (s < 0) return;
      slots[s] = i;
      used[i] = true;
      ctl.tap();
      if (!slots.contains(null)) finish(slots.map((e) => tiles[e!]).join() == word);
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
          p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
          final blink = bar < .3 && hold <= 0 && (time * 6).floor().isEven;
          p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
          hearts(p, lives, 3, 4, 3.6);
          final mascot = result == 1
              ? face('up', 'grin')
              : result == -1 || ctl.over
                  ? face('side', 'flat')
                  : ctl.player;
          p.spriteC(mascot, 41.5, 4.4 + hop.x * .05, scale: 5 / 9);
          if (ctl.streak >= 2) {
            p.text('STREAK ${ctl.streak}', 24, 3.8, size: 1.5, color: C.blue, center: true);
          }

          // clue card
          final s = pop.x.clamp(0.0, 1.3);
          p.rectScaled(4.6, cardY + .6, 40, cardH, s, C.orange);
          p.rectScaled(4, cardY, 40, cardH, s, C.white);
          if (s > .8) fitText(p, cur.clue, 5.5, cardY + .8, 37, cardH - 1.6, maxSize: 3, color: C.ink);

          // slots
          final sh = slotW * 1.25;
          final dx = wobble.x * .3;
          for (var i = 0; i < slots.length; i++) {
            final x = slotX(i) + (result == -1 ? dx : 0), y = slotY + (result == 1 ? hop.x * .12 : 0);
            final col = result == 1 ? C.blue : result == -1 ? C.orange : C.white;
            p.rect(x + .25, y + sh, slotW - .5, .5, col.withValues(alpha: slots[i] == null ? 1 : .35));
            if (slots[i] != null) {
              p.rect(x + .25, y, slotW - .5, sh, col);
              p.text(tiles[slots[i]!].toUpperCase(), x + slotW / 2, y + sh / 2 - slotW * .33,
                  size: slotW * .6, color: col == C.white ? C.ink : C.white, center: true);
            }
          }
          if (result == -1) {
            missNote(p, cur.answer.trim(), cur.explanation, slotY + sh + 2, tilesY - slotY - sh - 3);
          }

          // letter tiles
          for (var i = 0; i < tiles.length; i++) {
            final t = tileTopLeft(i);
            final k = (pop.x * 1.4 - i * .05).clamp(0.0, 1.3);
            p.rectScaled(t.dx + .5, t.dy + .5, tw, th, k, used[i] ? C.line : C.orange);
            p.rectScaled(t.dx, t.dy, tw, th, k, used[i] ? C.ink2 : C.white);
            if (!used[i] && k > .8) {
              p.text(tiles[i].toUpperCase(), t.dx + tw / 2, t.dy + th / 2 - 2, size: 3.4, color: C.ink, center: true);
            }
          }
        },
      );
}
