import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Prompt on top; tap the shuffled tiles in order to fill the slots, tap a
/// filled slot to send its tile back. A wrong order shows the right one for
/// 1.4s. 3 hearts, 20s per round.
class OrderGame extends GameWidget {
  final List<OrderRound> rounds;
  const OrderGame(super.ctl, this.rounds, {super.key});
  @override
  State<OrderGame> createState() => OrderState();
}

class OrderState extends LoopState<OrderGame> {
  static const cols = 48, cardY = 6.0, cardH = 11.0, perRow = 3, tw = 14.0, th = 7.0, gap = 1.0;
  double rows = 0, limit = 20, left = 20, bar = 1, hold = 0;
  int q = 0, lives = 3;
  int result = 0; // 1 right, -1 wrong (during hold)
  late final int n = runLength(widget.rounds);
  OrderRound get cur => widget.rounds[q];
  List<String> get items => cur.items;
  List<bool> used = [];
  List<int?> slots = []; // slot -> tile index
  final wobble = Spring(0, k: 380, d: 8);
  final hop = Spring(0, k: 300, d: 14);
  final pop = Spring(0, k: 380, d: 22);

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP THEM IN ORDER');
    newRound();
  }

  void newRound() {
    used = List.filled(items.length, false);
    slots = List.filled(items.length, null);
    result = 0;
    left = limit;
    pop
      ..x = 0
      ..target = 1;
  }

  double get gridH => ((items.length + perRow - 1) ~/ perRow) * (th + gap);
  double get slotsY => cardY + cardH + 4;
  double get poolY => max(slotsY + gridH + 10, rows - gridH - 6);
  Offset _topLeft(int i, double y) =>
      Offset((cols - (perRow * tw + (perRow - 1) * gap)) / 2 + (i % perRow) * (tw + gap), y + (i ~/ perRow) * (th + gap));
  Offset slotCenter(int i) => _topLeft(i, slotsY) + const Offset(tw / 2, th / 2);
  Offset tileCenter(int i) => _topLeft(i, poolY) + const Offset(tw / 2, th / 2);

  /// What slot [i] shows: its tile, or the right answer after a wrong order.
  String slotText(int i) => result == -1 ? cur.answer[i] : slots[i] == null ? '' : items[slots[i]!];

  @override
  void update(double dt) {
    pop.step(dt);
    wobble.step(dt);
    hop.step(dt);
    bar = approach(bar, left / limit, 14, dt);
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        if (++q >= n) return ctl.end();
        newRound();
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
    // a point per item, plus the usual streak bonus (streak counts this answer)
    ctl.answer(cur.qs, ok, at: Offset(24, slotsY + gridH / 2), points: items.length + (ctl.streak + 1) ~/ 3);
    if (ok) {
      hop.kick(-22);
      hold = .7;
      return;
    }
    wobble.kick(40);
    if (--lives <= 0) return ctl.end(delayMs: 1400);
    hold = 1.4;
  }

  bool _hit(Offset c, Offset tl) => c.dx >= tl.dx && c.dx < tl.dx + tw && c.dy >= tl.dy && c.dy < tl.dy + th;

  void down(Offset c) {
    if (ctl.over || hold > 0 || rows == 0) return;
    for (var i = 0; i < slots.length; i++) {
      final t = slots[i];
      if (t != null && _hit(c, _topLeft(i, slotsY))) {
        used[t] = false;
        slots[i] = null;
        ctl.tap();
        return;
      }
    }
    for (var i = 0; i < items.length; i++) {
      if (used[i] || !_hit(c, _topLeft(i, poolY))) continue;
      final s = slots.indexOf(null);
      if (s < 0) return;
      slots[s] = i;
      used[i] = true;
      ctl.tap();
      if (!slots.contains(null)) finish(listEquals([for (final t in slots) items[t!]], cur.answer));
      return;
    }
  }

  void tile(Px p, Offset tl, String text, Color col, double s) {
    p.rectScaled(tl.dx + .5, tl.dy + .5, tw, th, s, col == C.white ? C.orange : col == C.ink2 ? C.line : C.white);
    p.rectScaled(tl.dx, tl.dy, tw, th, s, col);
    if (s > .8 && text.isNotEmpty) {
      fitText(p, text, tl.dx + .8, tl.dy + .5, tw - 1.6, th - 1, maxSize: 2.6, color: col == C.white ? C.ink : C.white);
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
      final mascot = ctl.over && lives <= 0
          ? face('shut', 'o')
          : result == 1
          ? face('up', 'grin')
          : result == -1 || ctl.over
          ? face('side', 'flat')
          : ctl.player;
      p.spriteC(mascot, 41.5, 4.4 + hop.x * .05, scale: 5 / 9);
      if (ctl.streak >= 2) {
        p.text('STREAK ${ctl.streak}', 24, 3.8, size: 1.5, color: C.blue, center: true);
      }

      // prompt card
      final s = pop.x.clamp(0.0, 1.3);
      p.rectScaled(4.6, cardY + .6, 40, cardH, s, C.orange);
      p.rectScaled(4, cardY, 40, cardH, s, C.white);
      if (s > .8) fitText(p, cur.prompt, 5.5, cardY + .8, 37, cardH - 1.6, maxSize: 3, color: C.ink);

      // slots: numbered when empty; blue when right, the answer in orange when wrong
      for (var i = 0; i < slots.length; i++) {
        final tl = _topLeft(i, slotsY) + Offset(result == -1 ? wobble.x * .3 : 0, result == 1 ? hop.x * .12 : 0);
        final text = slotText(i);
        if (text.isEmpty) {
          p.rect(tl.dx, tl.dy + th - .5, tw, .5, C.white);
          p.text('${i + 1}', tl.dx + tw / 2, tl.dy + th / 2 - 1.2, size: 2, color: C.white.withValues(alpha: .35), center: true);
          continue;
        }
        tile(p, tl, text, result == 1 ? C.blue : result == -1 ? C.orange : C.white, 1);
      }

      // pool
      for (var i = 0; i < items.length; i++) {
        final k = (pop.x * 1.4 - i * .05).clamp(0.0, 1.3);
        tile(p, _topLeft(i, poolY), used[i] ? '' : items[i], used[i] ? C.ink2 : C.white, k);
      }
    },
  );
}
