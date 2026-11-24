import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Two labelled buckets at the bottom; 6 cards drop in one at a time. Tap or
/// swipe a side to send the card there. A wrong side bounces the card back
/// (a heart), then files it where it belongs. A round with every card right
/// first time is one right answer; any miss and it scores 0.
/// 3 hearts, 15s per round, down to 9s.
class SortGame extends GameWidget {
  final List<SortRound> rounds;
  const SortGame(super.ctl, this.rounds, {super.key});
  @override
  State<SortGame> createState() => SortState();
}

class SortState extends LoopState<SortGame> {
  static const cols = 48, cardY = 14.0, cw = 32.0, ch = 12.0, bw = 21.0, bh = 18.0, flyTime = .3;

  /// Seconds per round: 15s, down to 9s by round 10.
  static double limitFor(int q) => 15 - 6 * min(q, 10) / 10;

  double rows = 0, limit = 15, bar = 1, hold = 0, since = 0, flyT = 0, bounceT = 0;
  int q = 0, c = 0, lives = 3;
  int? side; // bucket the current card is flying to
  bool missed = false; // current card went the wrong way, or time ran out
  bool dirty = false; // a card this round went the wrong way
  List<int> inBucket = [0, 0];
  Offset flyFrom = Offset.zero;
  Offset? _from; // pointer down, for tap vs swipe
  late final int n = runLength(widget.rounds);
  SortRound get cur => widget.rounds[q];
  List<(String, int)> get cards => cur.cards;
  List<String> get labels => [cur.buckets.$1, cur.buckets.$2];
  final drop = Spring(0, k: 300, d: 18); // card y offset: falls in from above
  final wobble = Spring(0, k: 380, d: 8);
  final hop = Spring(0, k: 300, d: 14);

  @override
  void initState() {
    super.initState();
    ctl.hint('TAP OR SWIPE A SIDE');
    newRound();
  }

  void newRound() {
    // reading time from the longest card, fixed for the round
    limit = timeLimit(limitFor(q), cur, cards.map((c) => c.$1).reduce((a, b) => b.length > a.length ? b : a));
    since = 0;
    c = 0;
    dirty = false;
    inBucket = [0, 0];
    nextCard();
  }

  void nextCard() {
    side = null;
    missed = false;
    flyT = 0;
    drop
      ..x = -cardY - ch
      ..v = 0;
  }

  double get bucketY => max(cardY + ch + 14, rows - bh - 4);
  double bucketX(int s) => s == 0 ? 2 : 25;
  Offset bucketCenter(int s) => Offset(bucketX(s) + bw / 2, bucketY + bh / 2);

  Offset get cardCenter {
    final s = side;
    if (s == null) return Offset(24 + wobble.x * .3, cardY + ch / 2 + drop.x);
    final k = Curves.easeIn.transform((flyT / flyTime).clamp(0.0, 1.0));
    return Offset.lerp(flyFrom, bucketCenter(s), k)!;
  }

  @override
  void update(double dt) {
    drop.step(dt);
    wobble.step(dt);
    hop.step(dt);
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
    if (bounceT > 0) {
      // the timer waits while a wrong card bounces back
      if ((bounceT -= dt) <= 0) fly(cards[c].$2);
      return;
    }
    final s = side;
    if (s != null && (flyT += dt) >= flyTime) {
      inBucket[s]++;
      ctl.burst(bucketCenter(s), color: missed ? C.orange : C.blue, count: 8);
      if (++c >= cards.length) {
        if (!dirty) ctl.answer(const [], true, at: bucketCenter(s) - const Offset(0, 4));
        hop.kick(-22);
        hold = .6;
        return;
      }
      nextCard();
    }
    since += dt;
    if (since >= limit) timeUp();
  }

  void fly(int s) {
    flyFrom = cardCenter;
    side = s;
    flyT = 0;
  }

  /// Every card not yet sorted counts as one miss.
  void timeUp() {
    final s = side;
    if (s != null) {
      if (c + 1 >= cards.length) return; // the last card is already on its way
      // file the card in flight now; the round freezes during the hold
      inBucket[s]++;
      c++;
      side = null;
    }
    missed = true;
    ctl.answer([for (var i = c; i < cards.length && i < cur.qs.length; i++) cur.qs[i]], false,
        at: Offset(24, cardY + ch + 4), reveal: 'TIME UP');
    if (--lives <= 0) return ctl.end(delayMs: 1400);
    hold = 1.4;
  }

  void send(int s) {
    if (ctl.over || hold > 0 || bounceT > 0 || side != null || rows == 0) return;
    final qs = [if (c < cur.qs.length) cur.qs[c]];
    final right = cards[c].$2;
    if (s == right) {
      fly(s);
      ctl.log(qs, true); // scored with the round
      ctl.bump();
      return;
    }
    missed = dirty = true;
    bounceT = .6;
    wobble.kick(s == 0 ? -60 : 60);
    ctl.answer(qs, false, at: Offset(24, cardY + ch + 4), reveal: labels[right]);
    if (--lives <= 0) ctl.end(delayMs: 1400);
  }

  void down(Offset p) => _from = p;

  /// A tap picks the side it lands on; a horizontal swipe picks its direction.
  void up(Offset p) {
    final a = _from;
    _from = null;
    if (a == null) return;
    final d = p - a;
    if (d.distance < 1.5) return send(a.dx < cols / 2 ? 0 : 1);
    if (d.dx.abs() > d.dy.abs()) send(d.dx < 0 ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) => PixelStage(
    ctl: ctl,
    cols: cols,
    onDown: down,
    onUp: up,
    onCancel: () => _from = null,
    paint: (p) {
      rows = p.rows;

      // top bar: time, hearts, mascot
      p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
      final blink = bar < .3 && hold <= 0 && (time * 6).floor().isEven;
      p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
      hearts(p, lives, 3, 4, 4);
      final mascot = ctl.over && lives <= 0
          ? face('shut', 'o')
          : hold > 0 && !missed
          ? face('up', 'grin')
          : missed || ctl.over
          ? face('side', 'flat')
          : ctl.player;
      p.spriteC(mascot, 41.5, 4.8 + hop.x * .05, scale: 5 / 9);
      if (ctl.streak >= 2) {
        p.text('STREAK ${ctl.streak}', 24, 4.2, size: 1.5, color: C.blue, center: true);
      }

      // buckets: label, then a stripe per card filed
      for (final s in [0, 1]) {
        final x = bucketX(s), y = bucketY + (hold > 0 && !missed ? hop.x * .1 : 0);
        final col = side == s ? (missed ? C.orange : C.blue) : C.white;
        p.rect(x, y, bw, bh, col);
        p.rect(x + .6, y + .6, bw - 1.2, bh - 1.2, C.ink2);
        fitText(p, labels[s], x + 1, y + 1, bw - 2, 7, maxSize: 2.6, color: col == C.white ? C.white : col);
        for (var k = 0; k < inBucket[s]; k++) {
          p.rect(x + 2, y + bh - 2.2 - k * 1.4, bw - 4, .8, C.blue);
        }
        p.text(s == 0 ? '<' : '>', x + bw / 2, y - 4, size: 2.4, color: C.white, center: true);
      }

      // the falling card
      if (c < cards.length) {
        final m = cardCenter, x = m.dx - cw / 2, y = m.dy - ch / 2;
        final col = missed ? C.orange : side != null ? C.blue : C.white;
        p.rect(x + .6, y + .6, cw, ch, col == C.white ? C.orange : C.white);
        p.rect(x, y, cw, ch, col);
        fitText(p, cards[c].$1, x + 1, y + .5, cw - 2, ch - 1, maxSize: 3, color: col == C.white ? C.ink : C.white);
      }
    },
  );
}
