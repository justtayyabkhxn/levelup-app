import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Two columns of 4 tiles: prompts on the left, their answers shuffled on the
/// right. Tap a left tile, then its answer. 3 hearts, up to 10 rounds.
class MatchGame extends GameWidget {
  final List<MatchRound> rounds;
  const MatchGame(super.ctl, this.rounds, {super.key});
  @override
  State<MatchGame> createState() => MatchState();
}

class MatchState extends LoopState<MatchGame> {
  static const cols = 48, tw = 18.0, th = 11.0, gap = 3.0, lx = 3.0, rx = 27.0;
  double rows = 0, hold = 0, wobbleT = 0;
  int q = 0, lives = 3, misses = 0;
  int? sel; // selected left tile
  (int, int)? wrong; // (left pair, right slot) while it wobbles
  late final int n = min(10, widget.rounds.length);
  MatchRound get cur => widget.rounds[q];
  List<(String, String)> get pairs => cur.pairs;

  /// Right column: slot -> pair index.
  List<int> order = [];
  List<bool> locked = [];
  final wobble = Spring(0, k: 380, d: 8);
  final hop = Spring(0, k: 300, d: 14);
  final pop = Spring(0, k: 380, d: 22);

  @override
  void initState() {
    super.initState();
    ctl.hint('MATCH THE PAIRS');
    newRound();
  }

  void newRound() {
    order = List.generate(pairs.length, (i) => i)..shuffle(rng);
    locked = List.filled(pairs.length, false);
    misses = 0;
    sel = null;
    wrong = null;
    pop
      ..x = 0
      ..target = 1;
  }

  int slotOf(int pair) => order.indexOf(pair);
  double get topY => max(10.0, (rows - pairs.length * (th + gap)) / 2 + 3);
  double tileY(int i) => topY + i * (th + gap);
  Offset leftCenter(int i) => Offset(lx + tw / 2, tileY(i) + th / 2);
  Offset rightCenter(int s) => Offset(rx + tw / 2, tileY(s) + th / 2);

  @override
  void update(double dt) {
    wobble.step(dt);
    hop.step(dt);
    pop.step(dt);
    if (wobbleT > 0 && (wobbleT -= dt) <= 0) wrong = null;
    if (hold > 0 && (hold -= dt) <= 0) {
      if (q + 1 >= n) return ctl.end(); // q stays on the last round: it is still painted
      q++;
      newRound();
    }
  }

  bool _hit(Offset c, double x, int row) => c.dx >= x && c.dx < x + tw && c.dy >= tileY(row) && c.dy < tileY(row) + th;

  void down(Offset c) {
    if (ctl.over || hold > 0 || wrong != null || rows == 0) return;
    for (var i = 0; i < pairs.length; i++) {
      if (!locked[i] && _hit(c, lx, i)) {
        sel = i;
        ctl.tap();
        return;
      }
    }
    final l = sel;
    if (l == null) return;
    for (var s = 0; s < pairs.length; s++) {
      if (locked[order[s]] || !_hit(c, rx, s)) continue;
      final qs = [if (l < cur.qs.length) cur.qs[l]];
      final at = Offset(24, tileY(s) + th / 2);
      sel = null;
      if (order[s] != l) {
        misses++;
        wrong = (l, s);
        wobbleT = .5;
        wobble.kick(40);
        ctl.answer(qs, false, at: at);
        if (--lives <= 0) ctl.end(delayMs: 1400);
        return;
      }
      locked[l] = true;
      ctl.answer(qs, true, at: at, points: 1);
      if (locked.every((e) => e)) {
        if (misses == 0) {
          ctl.add(2, at: at - const Offset(0, 5));
          ctl.popText(at - const Offset(0, 9), 'PERFECT', C.blue);
        }
        hop.kick(-22);
        hold = .8;
      }
      return;
    }
  }

  void tile(Px p, double x, double y, String text, Color col, double s) {
    p.rectScaled(x + .6, y + .6, tw, th, s, col == C.white ? C.orange : C.white);
    p.rectScaled(x, y, tw, th, s, col);
    if (s > .8) fitText(p, text, x + 1, y + .5, tw - 2, th - 1, maxSize: 2.6, color: col == C.white ? C.ink : C.white);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
    ctl: ctl,
    cols: cols,
    onDown: down,
    paint: (p) {
      rows = p.rows;
      hearts(p, lives, 3, 4, 4);
      final mascot = ctl.over && lives <= 0
          ? face('shut', 'o')
          : hold > 0
          ? face('up', 'grin')
          : wrong != null
          ? face('side', 'flat')
          : ctl.player;
      p.spriteC(mascot, 41.5, 4.8 + hop.x * .05, scale: 5 / 9);
      p.text('${min(q + 1, n)}/$n', 33, 3.2, size: 1.5, color: C.white, center: true);

      // link lines between locked pairs
      for (var i = 0; i < pairs.length; i++) {
        if (!locked[i]) continue;
        final a = leftCenter(i) + const Offset(tw / 2, 0), b = rightCenter(slotOf(i)) - const Offset(tw / 2, 0);
        for (var k = 0; k <= 12; k++) {
          final o = Offset.lerp(a, b, k / 12)!;
          p.rect(o.dx - .4, o.dy - .4, .8, .8, C.green);
        }
      }

      final s = pop.x.clamp(0.0, 1.3), w = wrong;
      for (var i = 0; i < pairs.length; i++) {
        final lCol = locked[i]
            ? C.green
            : w?.$1 == i
            ? C.orange
            : sel == i
            ? C.blue
            : C.white;
        tile(p, lx + (w?.$1 == i ? wobble.x * .3 : 0), tileY(i), pairs[i].$1, lCol, s);
        final pr = order[i];
        final rCol = locked[pr]
            ? C.green
            : w?.$2 == i
            ? C.orange
            : C.white;
        tile(p, rx + (w?.$2 == i ? wobble.x * .3 : 0), tileY(i), pairs[pr].$2, rCol, s);
      }
    },
  );
}
