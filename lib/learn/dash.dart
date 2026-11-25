import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';
import 'ui.dart';

/// Three lanes: the right answer and two wrong ones, shuffled (web: dashLanes).
List<String> dashLanes(QuizRound r, Random rng) {
  final wrong = r.options.where((o) => o != r.answer).toList()..shuffle(rng);
  return [r.answer, ...wrong.take(2)]..shuffle(rng);
}

/// Lane runner: three answer gates rush down the road at the runner. Swipe or
/// tap a lane so the runner is in the right answer's lane when the gates
/// arrive. 7s a round, down to 3.5s by round 15. A wrong gate costs a heart.
class DashGame extends GameWidget {
  final List<QuizRound> rounds;
  const DashGame(super.ctl, this.rounds, {super.key});
  @override
  State<DashGame> createState() => DashState();
}

class DashState extends LoopState<DashGame> {
  static const cols = 48, cardY = 7.0, cardH = 12.0, roadX = 4.0, roadW = 40.0, laneW = roadW / 3;
  static const gateW = 12.0, gateH = 7.0, runnerH = 6.0;

  static double limitFor(int q) => 7 - 3.5 * min(q, 15) / 15;

  double rows = 0, limit = 7, bar = 1, hold = 0, since = 0, roll = 0;
  int q = 0, lives = 3, lane = 1, hit = -1;
  late final int n = runLength(widget.rounds);
  List<String> lanes = const [];
  Offset? start;
  bool moved = false;
  QuizRound get cur => widget.rounds[q];
  bool get ok => hit != -1 && lanes[hit] == cur.answer;
  double get roadTop => cardY + cardH + 2;
  double get runnerY => rows - runnerH - 2;
  double laneX(int l) => roadX + laneW * (l + .5);
  final runnerX = Spring(roadX + laneW * 1.5, k: 600, d: 30);
  final cardPop = Spring(0, k: 380, d: 22);
  final bob = Spring(0, k: 420, d: 14);

  @override
  void initState() {
    super.initState();
    ctl.hint('RUN THROUGH THE RIGHT GATE');
    newRound();
  }

  void newRound() {
    limit = timeLimit(limitFor(q), cur, cur.prompt);
    lanes = dashLanes(cur, rng);
    hit = -1;
    since = 0;
    cardPop
      ..x = 0
      ..target = 1;
  }

  /// The gate row's top: from above the road to just over the runner.
  double gateY() {
    final p = (since / limit).clamp(0.0, 1.0);
    final y0 = roadTop - gateH, y1 = runnerY - gateH;
    return y0 + (y1 - y0) * p;
  }

  void move(int to) {
    if (ctl.over || hold > 0) return;
    lane = to.clamp(0, 2);
    runnerX.target = laneX(lane);
  }

  @override
  void update(double dt) {
    cardPop.step(dt);
    bob.step(dt);
    runnerX.step(dt);
    bar = approach(bar, 1 - since / limit, 14, dt);
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0) {
        if (q + 1 >= n) return ctl.end();
        q++;
        newRound();
      }
      return;
    }
    since += dt;
    roll = (roll + dt * 30) % 4; // lane dashes scroll to sell the speed
    if (since >= limit) arrive();
  }

  void arrive() {
    if (ctl.over || hold > 0 || rows == 0) return;
    hit = lane;
    final at = Offset(laneX(lane), runnerY);
    ctl.burst(at, color: ok ? C.blue : C.white, count: 14);
    ctl.answer(cur.qs, ok, at: at, reveal: ok ? null : cur.answer);
    if (ok) {
      bob.kick(-18);
      hold = .45;
      return;
    }
    bob.kick(22);
    if (--lives <= 0) return ctl.end(delayMs: 1400);
    hold = 1.4;
  }

  void down(Offset c) {
    start = c;
    moved = false;
  }

  /// A swipe moves one lane as soon as the finger has travelled 2.5 cells.
  void drag(Offset c) {
    final s = start;
    if (s == null || moved) return;
    final dx = c.dx - s.dx;
    if (dx.abs() > 2.5) {
      moved = true;
      move(lane + dx.sign.toInt());
    }
  }

  /// No swipe: a tap on the road picks the lane under the finger.
  void up(Offset c) {
    final s = start;
    start = null;
    if (s == null || moved || c.dy < roadTop) return;
    move(((c.dx - roadX) / laneW).floor());
  }

  @override
  Widget build(BuildContext context) => PixelStage(
    ctl: ctl,
    cols: cols,
    onDown: down,
    onMove: drag,
    onUp: up,
    onCancel: () => start = null,
    paint: (p) {
      rows = p.rows;

      // road and scrolling lane dashes
      p.rect(roadX, roadTop, roadW, rows - roadTop - 1, C.ink.withValues(alpha: .35));
      for (var l = 1; l < 3; l++) {
        for (var y = roadTop + roll; y < rows - 1; y += 4) {
          p.rect(roadX + laneW * l - .3, y, .6, 2, C.white.withValues(alpha: .35));
        }
      }

      // gates: white, then blue for the right one and orange for a wrong hit
      final gy = gateY();
      for (var i = 0; i < lanes.length; i++) {
        final x = laneX(i) - gateW / 2;
        final right = lanes[i] == cur.answer;
        final col = hit == -1 ? C.white : right ? C.blue : i == hit ? C.orange : C.white.withValues(alpha: .4);
        p.rect(x + .5, gy + .5, gateW, gateH, C.blue.withValues(alpha: .6));
        p.rect(x, gy, gateW, gateH, col);
        fitText(p, lanes[i], x + .6, gy + .6, gateW - 1.2, gateH - 1.2,
            maxSize: 2.2, color: col == C.blue || col == C.orange ? C.white : C.ink);
      }

      // the runner
      final rx = runnerX.x - runnerH / 2, ry = runnerY + bob.x * .15;
      p.rect(rx - .5, ry - .5, runnerH + 1, runnerH + 1, C.orange); // orange rim, white face plate
      p.rect(rx, ry, runnerH, runnerH, C.white);
      final mood = hit == -1 ? ctl.player : ok ? face('up', 'grin') : face('side', 'flat');
      p.spriteC(mood, runnerX.x, ry + runnerH / 2, scale: 5 / 9);

      // top bar: time, hearts, mascot
      p.rect(4, 2, 40, .8, C.orange.withValues(alpha: .18));
      final blink = bar < .3 && hold <= 0 && (time * 6).floor().isEven;
      p.rect(4, 2, 40 * bar.clamp(0.0, 1.0), .8, blink ? C.white : C.orange);
      hearts(p, lives, 3, 4, 4);
      if (ctl.streak >= 2) {
        p.text('STREAK ${ctl.streak}', 24, 4.2, size: 1.5, color: C.blue, center: true);
      }

      // prompt card
      final cs = cardPop.x.clamp(0.0, 1.3);
      final cardCol = hold > 0 || ctl.over ? (ok ? C.blue : C.orange) : C.white;
      p.rectScaled(4.6, cardY + .6, 40, cardH, cs, C.orange);
      p.rectScaled(4, cardY, 40, cardH, cs, cardCol);
      if (cs > .8) {
        fitText(p, cur.prompt, 5.5, cardY + .8, 37, cardH - 1.6,
            maxSize: 3.4, color: cardCol == C.white ? C.ink : C.white);
      }
      if (hit != -1 && !ok) missNote(p, cur.answer, cur.explanation, cardY + cardH + 1.5, 10);
    },
  );
}
