// Game kit: every game is a GameWidget drawn on a PixelStage inside a GameShell.
// The shell owns score, best, coins, the start card, game over, particles,
// shake and flash. Restart = rebuild the game with a new key, so games never
// need reset logic.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'learn/rounds.dart';
import 'pixel.dart';
import 'sound.dart';
import 'store.dart';

class GameInfo {
  final String id, name, hint;
  final Sprite icon;
  final GameWidget Function(GameCtl ctl) make;

  /// How to play, shown on the start card: (label, text), e.g. ('TAP', 'drop the block').
  final List<(String, String)> rules;

  /// Picks the music; every run is submitted to the server (coins come from it).
  final String subject;
  const GameInfo(this.id, this.name, this.hint, this.icon, this.make,
      {this.rules = const [], this.subject = ''});
}

abstract class GameWidget extends StatefulWidget {
  final GameCtl ctl;
  const GameWidget(this.ctl, {super.key});
}

class _Particle {
  Offset p, v;
  final Color c;
  double life, size;
  final String? text;
  _Particle(this.p, this.v, this.c, this.life, this.size, [this.text]);
}

/// Handed to every game. All positions are in stage CELLS.
class GameCtl extends ChangeNotifier {
  int score = 0;
  bool over = false;
  double cell = 10; // pixel size of one stage cell, set by PixelStage
  final Random rng = Random();
  final Sprite player; // the player's chosen face, 9x9 orange
  GameCtl(this.player, {this.calm = false});

  /// Reduced motion: shake and flash become no-ops.
  final bool calm;

  /// Bumped once per game frame; PixelStage repaints from it (no widget rebuild).
  final frame = ValueNotifier<int>(0);

  final _parts = <_Particle>[];
  double _shake = 0, _flash = 0, _hintT = 0;
  String _hint = '';

  /// In-game instruction banner (top of the stage, fades after ~2.5s).
  /// Use at run start ("TAP TO DROP") and when a new mechanic appears.
  void hint(String text) {
    _hint = text;
    _hintT = 2.5;
  }
  Color _flashColor = C.white;
  VoidCallback? _onOver;

  /// Fires the moment the run ends (before the end delay); learning runs submit from here.
  VoidCallback? _onEnd;

  int _chain = 0, _lastAdd = 0;

  /// Learning runs: every answer, in order ({q, topic, ok}), plus counts and the current streak.
  final answers = <Map<String, dynamic>>[];
  int correct = 0, total = 0, streak = 0;

  /// Records a round's answer for each of its source questions ([qs]). Right: +1
  /// point plus 1 more per 3 in a row, at most +2 ([points] overrides that).
  /// Wrong: hit, and [reveal] (the right answer) pops up at [at] (cells).
  void answer(List<Qref> qs, bool ok,
      {Offset at = const Offset(24, 20), String? reveal, int? points}) {
    total++;
    log(qs, ok);
    if (ok) {
      correct++;
      streak++;
      add(points ?? 1 + min(streak ~/ 3, 2), at: at);
      bump();
    } else {
      streak = 0;
      hit();
      if (reveal != null) popText(at, reveal, C.orange);
    }
  }

  /// Adds [qs] to the answers sent with the run, without scoring them.
  void log(List<Qref> qs, bool ok) {
    for (final q in qs) {
      if (answers.length < 50) answers.add({'q': q.q, 'topic': q.topic, 'ok': ok}); // server cap
    }
  }

  void add(int n, {Offset? at, Color color = C.orange}) {
    if (over) return;
    score += n;
    // coin pitch climbs while points keep coming (resets after a 1.2s pause)
    final now = DateTime.now().millisecondsSinceEpoch;
    _chain = now - _lastAdd < 1200 ? _chain + 1 : 0;
    _lastAdd = now;
    Sfx.play('coin', pitch: 1 + min(_chain, 12) * .05, vol: .8);
    if (at != null) {
      burst(at, color: color, count: 6 + n.clamp(0, 10));
      popText(at, '+$n', color);
    }
    notifyListeners();
  }

  void setScore(int s) {
    if (over) return;
    score = s;
    notifyListeners();
  }

  /// Ends the run (idempotent). Shake + heavy haptic included.
  void end({int delayMs = 650}) {
    if (over) return;
    over = true;
    shake(10);
    _buzz(HapticFeedback.mediumImpact);
    Sfx.play('hit');
    notifyListeners();
    _onEnd?.call();
    Future.delayed(Duration(milliseconds: delayMs), () => _onOver?.call());
  }

  /// Square pixel particles flying out from [at] (cells).
  void burst(Offset at, {Color color = C.orange, int count = 12, double speed = 14}) {
    for (var i = 0; i < count; i++) {
      final a = rng.nextDouble() * pi * 2, s = speed * (.4 + rng.nextDouble());
      // velocity in dp (~9dp units) so bursts read the same at any grid size;
      // particle squares stay small and crisp
      _parts.add(_Particle(at * cell, Offset(cos(a), sin(a) - .6) * s * 9, color,
          .5 + rng.nextDouble() * .5, 3 + rng.nextDouble() * 3));
    }
  }

  /// Floating text that rises and fades, e.g. "+3", "PERFECT".
  void popText(Offset at, String text, [Color color = C.white]) {
    _parts.add(_Particle(at * cell, const Offset(0, -70), color, .9, 18, text));
    if (RegExp('PERFECT|COMBO|CLEAR|STREAK|NEW|CHAIN|STEPS').hasMatch(text)) Sfx.play('perfect');
  }

  void shake([double px = 6]) {
    if (!calm) _shake = max(_shake, px);
  }

  void flash([Color c = C.white, double strength = .5]) {
    if (calm) return;
    _flashColor = c;
    _flash = strength;
  }

  /// Feedback slots (haptic + sound): tap = action, bump = good, hit = damage/miss.
  void tap() {
    _buzz(HapticFeedback.selectionClick);
    Sfx.play('tap', pitch: .95 + rng.nextDouble() * .1, vol: .55);
  }

  void bump() {
    _buzz(HapticFeedback.lightImpact);
    Sfx.play('good', vol: .7);
  }

  void hit() {
    _buzz(HapticFeedback.mediumImpact);
    Sfx.play('hit', vol: .8);
  }

  /// Named effect for game-specific moments: 'jump', 'whoosh', 'unlock', ...
  void sfx(String name, {double pitch = 1}) => Sfx.play(name, pitch: pitch);
}

/// The one gate every haptic goes through.
void _buzz(Future<void> Function() f) {
  if (Store.haptics) f();
}

// ---------------------------------------------------------------- motion helpers

/// Frame-rate independent exponential smoothing of [a] toward [b].
/// [rate] ~ how many "e-folds" per second (8 = snappy, 20 = near instant).
double approach(double a, double b, double rate, double dt) => b + (a - b) * exp(-rate * dt);

Offset approachO(Offset a, Offset b, double rate, double dt) => b + (a - b) * exp(-rate * dt);

/// Damped spring for juicy values (scale pops, wobbles, squash). Call
/// [step] once per update; [kick] adds an impulse. Defaults are slightly
/// underdamped: one soft overshoot, then rest.
class Spring {
  double x, v = 0, target;
  final double k, d;
  Spring(this.x, {this.k = 420, this.d = 26}) : target = x;
  double step(double dt) {
    v += (k * (target - x) - d * v) * dt;
    x += v * dt;
    return x;
  }

  void kick(double impulse) => v += impulse;
}

/// Base state with a fixed-step game loop: [update] runs at exactly 120 Hz
/// (several times per frame if needed), so physics is identical on 60/90/120 Hz
/// screens and never explodes on a slow frame. It stops once the run is over,
/// but the game keeps repainting so death animations still show.
abstract class LoopState<T extends GameWidget> extends State<T>
    with SingleTickerProviderStateMixin {
  static const step = 1 / 120;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _acc = 0;

  /// Seconds since this run started (advances in fixed steps, also after game over).
  double time = 0;
  GameCtl get ctl => widget.ctl;
  Random get rng => ctl.rng;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      final dt = (e - _last).inMicroseconds / 1e6;
      _last = e;
      _acc += min(dt, .1);
      for (var n = 0; _acc >= step && n < 12; n++) {
        _acc -= step;
        time += step;
        if (!ctl.over) update(step);
      }
      ctl.frame.value++;
    })
      ..start();
  }

  void update(double dt);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// Drawing helper; all units are cells. (0,0) is the top-left of the stage.
class Px {
  final Canvas c;
  final double cs;
  final int cols;
  final double rows;
  Px(this.c, this.cs, this.cols, this.rows);
  static final _paint = Paint()..isAntiAlias = false;

  void rect(double x, double y, double w, double h, Color col) {
    _paint.color = col;
    c.drawRect(Rect.fromLTWH(x * cs, y * cs, w * cs, h * cs), _paint);
  }

  /// Rect scaled around its centre by [s] (pop/build effects).
  void rectScaled(double x, double y, double w, double h, double s, Color col) {
    if (s <= 0) return;
    rect(x + w * (1 - s) / 2, y + h * (1 - s) / 2, w * s, h * s, col);
  }

  /// Outline box, [t] cells thick.
  void box(double x, double y, double w, double h, Color col, [double t = 1]) {
    rect(x, y, w, t, col);
    rect(x, y + h - t, w, t, col);
    rect(x, y, t, h, col);
    rect(x + w - t, y, t, h, col);
  }

  /// Draws a sprite with its top-left at (x,y); each sprite pixel = [scale] cells.
  /// [sx]/[sy] stretch it non-uniformly (squash & stretch).
  void sprite(Sprite s, double x, double y,
      {double scale = 1,
      double sx = 1,
      double sy = 1,
      int frame = 0,
      bool invert = false,
      double opacity = 1,
      Color? tint}) {
    final f = s.frames[frame % s.frames.length];
    paintPixels(c, tint == null ? f : [for (final p in f) (p.$1, p.$2, tint)], s.w, s.h,
        Rect.fromLTWH(x * cs, y * cs, s.w * scale * sx * cs, s.h * scale * sy * cs),
        invert: invert, opacity: opacity);
  }

  /// Sprite centred on (cx,cy).
  void spriteC(Sprite s, double cx, double cy,
          {double scale = 1,
          double sx = 1,
          double sy = 1,
          int frame = 0,
          bool invert = false,
          double opacity = 1,
          Color? tint}) =>
      sprite(s, cx - s.w * scale * sx / 2, cy - s.h * scale * sy / 2,
          scale: scale, sx: sx, sy: sy, frame: frame, invert: invert, opacity: opacity, tint: tint);

  /// Sprite standing on (cx, footY): squash keeps the feet planted.
  void spriteFoot(Sprite s, double cx, double footY,
          {double scale = 1,
          double sx = 1,
          double sy = 1,
          int frame = 0,
          bool invert = false,
          double opacity = 1,
          Color? tint}) =>
      sprite(s, cx - s.w * scale * sx / 2, footY - s.h * scale * sy,
          scale: scale, sx: sx, sy: sy, frame: frame, invert: invert, opacity: opacity, tint: tint);

  /// Pixel-font text; [size] is cap height in cells. Centred on x when [center].
  void text(String s, double x, double y,
      {double size = 2, Color color = C.white, bool center = false}) {
    final tp = TextPainter(
        text: TextSpan(text: s, style: pixelText(size * cs, color)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, Offset(x * cs - (center ? tp.width / 2 : 0), y * cs));
  }
}

/// The game's canvas: [cols] cells wide, rows fill the height. Pointer
/// callbacks give cell coordinates. Swipe fires on release after > 1.5 cells.
class PixelStage extends StatefulWidget {
  final GameCtl ctl;
  final int cols;
  final void Function(Px p) paint;
  final void Function(Offset cell)? onDown, onMove, onUp;

  /// The pointer was taken away (system gesture, ...): no onUp follows.
  final VoidCallback? onCancel;
  final void Function(int dx, int dy)? onSwipe;
  final bool grid;
  const PixelStage(
      {super.key,
      required this.ctl,
      required this.cols,
      required this.paint,
      this.onDown,
      this.onMove,
      this.onUp,
      this.onCancel,
      this.onSwipe,
      this.grid = true});
  @override
  State<PixelStage> createState() => _PixelStageState();
}

class _PixelStageState extends State<PixelStage> {
  Offset? _start;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, bc) {
        final cs = bc.maxWidth / widget.cols;
        widget.ctl.cell = cs;
        Offset cell(Offset o) => o / cs;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            _start = e.localPosition;
            widget.onDown?.call(cell(e.localPosition));
          },
          onPointerMove: (e) => widget.onMove?.call(cell(e.localPosition)),
          onPointerCancel: (_) {
            _start = null;
            widget.onCancel?.call();
          },
          onPointerUp: (e) {
            widget.onUp?.call(cell(e.localPosition));
            final s = _start;
            if (s == null || widget.onSwipe == null) return;
            final d = (e.localPosition - s) / cs;
            if (d.distance < 1.5) return;
            d.dx.abs() > d.dy.abs()
                ? widget.onSwipe!(d.dx.sign.toInt(), 0)
                : widget.onSwipe!(0, d.dy.sign.toInt());
          },
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(bc.maxWidth, bc.maxHeight),
              isComplex: true,
              willChange: true,
              painter: _StagePainter(widget.paint, widget.cols, widget.grid, widget.ctl.frame),
            ),
          ),
        );
      });
}

class _StagePainter extends CustomPainter {
  final void Function(Px) draw;
  final int cols;
  final bool grid;
  _StagePainter(this.draw, this.cols, this.grid, Listenable repaint) : super(repaint: repaint);
  static final _bg = Paint()..color = C.ink;
  static final _dot = Paint()
    ..color = const Color(0xFF2C2C2C)
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.square;
  static Float32List? _dots;
  static Size _dotsFor = Size.zero;
  static int _dotsCols = 0;

  @override
  void paint(Canvas c, Size s) {
    final cs = s.width / cols;
    final p = Px(c, cs, cols, s.height / cs);
    c.drawRect(Offset.zero & s, _bg);
    if (grid) {
      // dot-matrix backdrop, one dot per ~14dp, rebuilt only when the size changes
      if (_dots == null || _dotsFor != s || _dotsCols != cols) {
        final every = max(1, (14 / cs).round()) * cs;
        final pts = <double>[];
        for (var y = every / 2; y < s.height; y += every) {
          for (var x = every / 2; x < s.width; x += every) {
            pts.addAll([x, y]);
          }
        }
        _dots = Float32List.fromList(pts);
        _dotsFor = s;
        _dotsCols = cols;
      }
      c.drawRawPoints(PointMode.points, _dots!, _dot);
    }
    draw(p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

// ---------------------------------------------------------------- shell

class GameShell extends StatefulWidget {
  final GameInfo info;
  const GameShell(this.info, {super.key});
  @override
  State<GameShell> createState() => _GameShellState();
}

enum _Phase { ready, play, over }

class _GameShellState extends State<GameShell> with SingleTickerProviderStateMixin {
  late GameCtl ctl;
  late final Ticker _fx;
  Duration _last = Duration.zero;
  int run = 0;
  _Phase phase = _Phase.ready;
  bool newBest = false;
  int earned = 0;
  DateTime _startedAt = DateTime.now();

  /// My week board before the current run (verified learners only; never a
  /// stale offline copy), and how many places the last run climbed.
  Board? _week;
  int climbed = 0;
  bool get _ranked => Store.profile?.emailVerified == true;

  @override
  void initState() {
    super.initState();
    _newCtl();
    _fx = createTicker(_tickFx)..start();
    Sfx.music(widget.info.subject.isEmpty ? 'game' : widget.info.subject);
    if (_ranked) {
      Api.i.leaderboard('week', live: true).then((b) {
        _week = b;
      }, onError: (_) {});
    }
  }

  final _fxTick = ValueNotifier<int>(0); // repaints particles/shake without rebuilding

  void _newCtl() {
    final c = GameCtl(faceAt(Store.face.value),
        calm: WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations)
      .._onOver = _gameOver;
    c._onEnd = () => _submit(c);
    ctl = c;
  }

  void _tickFx(Duration e) {
    var dt = (e - _last).inMicroseconds / 1e6;
    _last = e;
    if (dt > .05) dt = .05;
    final parts = ctl._parts;
    for (final p in parts) {
      p.life -= dt;
      p.p += p.v * dt;
      if (p.text == null) p.v += Offset(0, 360 * dt);
    }
    parts.removeWhere((p) => p.life <= 0);
    ctl._shake = max(0, ctl._shake - dt * 40);
    ctl._flash = max(0, ctl._flash - dt * 2.5);
    if (ctl._hintT > 0) {
      ctl._hintT = max(0, ctl._hintT - dt);
      _fxTick.value++;
    }
    if (parts.isNotEmpty || ctl._shake > 0 || ctl._flash > 0) _fxTick.value++;
  }

  void _gameOver() {
    if (!mounted) return;
    Sfx.play(newBest ? 'best' : 'over');
    setState(() => phase = _Phase.over); // _submit already ran at end()
  }

  /// Runs from [GameCtl.end] (once), so leaving during the end delay still
  /// submits. Sets the local coin estimate now and swaps in the server's
  /// number later (submitRun queues the run when offline).
  Future<void> _submit(GameCtl c) async {
    final id = widget.info.id;
    final shownBest = Store.best(id); // folds in the server's and the legacy game's best
    newBest = c.score > 0 && c.score > shownBest;
    earned = c.total == 0 ? 0 : coinsFor(c.correct, c.total, newBest);
    if (c.total == 0) return; // questions never loaded: nothing to submit
    RunResult? res;
    try {
      res = await Api.i.submitRun(RunSubmit(
          game: id,
          score: c.score,
          correct: c.correct,
          total: c.total,
          durationMs: DateTime.now().difference(_startedAt).inMilliseconds,
          answers: c.answers));
    } catch (_) {} // rejected run: keep the estimate
    Store.record(id, c.score); // after submitRun, which compares against the old best
    Store.addCoins(res?.coinsEarned ?? earned);
    if (!mounted || c != ctl) return;
    setState(() {
      // the server's newBest ignores the legacy fold: never claim one under a higher BEST
      newBest = (res?.newBest ?? newBest) && c.score > shownBest;
      earned = res?.coinsEarned ?? earned;
    });
    if (!_ranked) return;
    // "You climbed N places!": silent on any failure, results are already up
    final before = _week;
    try {
      final after = _week = await Api.i.leaderboard('week', fresh: true);
      final (b, a) = (before?.myRank, after.myRank);
      // a different endsAt means the week rolled over: the ranks don't compare
      if (b != null && a != null && a < b && before!.endsAt == after.endsAt && mounted && c == ctl) {
        setState(() => climbed = b - a);
      }
    } catch (_) {}
  }

  void _start() {
    Sfx.play('start');
    _buzz(HapticFeedback.lightImpact);
    _startedAt = DateTime.now();
    setState(() {
      _newCtl();
      run++;
      climbed = 0;
      phase = _Phase.play;
    });
  }

  @override
  void dispose() {
    _fx.dispose();
    _fxTick.dispose();
    Sfx.music('home');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final r = ctl.rng;
    return Scaffold(
      backgroundColor: C.ink,
      body: SafeArea(
        child: Column(children: [
          // top bar
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
            child: Row(children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Transform.flip(flipX: false, child: PixelArt(arrowArt, size: 22, build: false)),
              ),
              const SizedBox(width: 4),
              Expanded(child: Text(info.name.toUpperCase(), style: pixelText(16))),
              ListenableBuilder(
                listenable: ctl,
                builder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  TweenAnimationBuilder<double>(
                    key: ValueKey(ctl.score),
                    tween: Tween(begin: ctl.calm ? 1 : 1.35, end: 1),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    builder: (_, s, child) => Transform.scale(scale: s, child: child),
                    child: Text('${ctl.score}', style: pixelText(26, C.orange)),
                  ),
                  Text('BEST ${Store.best(info.id)}', style: pixelText(10, Colors.white54, false)),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: ClipRect(
              child: Stack(fit: StackFit.expand, children: [
                AnimatedBuilder(
                  animation: _fxTick,
                  builder: (_, child) {
                    final sh = ctl._shake;
                    return Transform.translate(
                        offset: Offset((r.nextDouble() - .5) * sh, (r.nextDouble() - .5) * sh),
                        child: child);
                  },
                  child: phase == _Phase.ready
                      ? const ColoredBox(color: C.ink)
                      : KeyedSubtree(key: ValueKey(run), child: info.make(ctl)),
                ),
                IgnorePointer(
                    child: RepaintBoundary(child: CustomPaint(painter: _FxPainter(ctl, _fxTick)))),
                if (phase == _Phase.ready) _ReadyCard(info, onGo: _start),
                if (phase == _Phase.over)
                  _OverCard(
                    key: ValueKey('over$run'),
                    score: ctl.score,
                    best: Store.best(info.id),
                    newBest: newBest,
                    earned: earned,
                    climbed: climbed,
                    onAgain: _start,
                    onHome: () => Navigator.pop(context),
                  ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FxPainter extends CustomPainter {
  final GameCtl ctl;
  _FxPainter(this.ctl, Listenable repaint) : super(repaint: repaint);
  static final p = Paint()..isAntiAlias = false;
  @override
  void paint(Canvas c, Size s) {
    if (ctl._hintT > 0) {
      final a = (ctl._hintT / .4).clamp(0.0, 1.0) * ((2.5 - ctl._hintT) / .2).clamp(0.0, 1.0);
      final tp = TextPainter(
          text: TextSpan(text: ctl._hint, style: pixelText(13, C.white.withValues(alpha: a))),
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: s.width - 32);
      final r = Rect.fromCenter(
          center: Offset(s.width / 2, 34), width: tp.width + 24, height: tp.height + 14);
      c.drawRect(r, p..color = C.orange.withValues(alpha: a));
      tp.paint(c, r.topLeft + const Offset(12, 7));
    }
    if (ctl._flash > 0) {
      c.drawRect(Offset.zero & s, p..color = ctl._flashColor.withValues(alpha: ctl._flash.clamp(0, 1)));
    }
    for (final q in ctl._parts) {
      final a = q.life.clamp(0.0, 1.0);
      if (q.text != null) {
        final tp = TextPainter(
            text: TextSpan(text: q.text, style: pixelText(q.size, q.c.withValues(alpha: a))),
            textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(c, q.p - Offset(tp.width / 2, tp.height / 2));
      } else {
        p.color = q.c.withValues(alpha: a);
        c.drawRect(Rect.fromCenter(center: q.p, width: q.size, height: q.size), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

class _ReadyCard extends StatelessWidget {
  final GameInfo info;
  final VoidCallback onGo;
  const _ReadyCard(this.info, {required this.onGo});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onGo,
        behavior: HitTestBehavior.opaque,
        child: Center(
          child: SingleChildScrollView(
           child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              color: C.orange,
              padding: const EdgeInsets.all(20),
              child: PixelArt(info.icon, size: 80, invert: true, fps: 4),
            ),
            const SizedBox(height: 20),
            Text(info.name.toUpperCase(), style: pixelText(30)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(info.hint,
                  textAlign: TextAlign.center, style: pixelText(13, Colors.white70, false)),
            ),
            if (info.rules.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 28),
                padding: const EdgeInsets.all(14),
                color: C.ink2,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('HOW TO PLAY', style: pixelText(10, C.orange)),
                  const SizedBox(height: 10),
                  for (final (label, text) in info.rules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 62,
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          color: label == 'AVOID' ? C.white : (label == 'BONUS' ? C.blue : C.orange),
                          alignment: Alignment.center,
                          child: Text(label, style: pixelText(9, label == 'AVOID' ? C.ink : C.white)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(text, style: pixelText(11, Colors.white, false))),
                      ]),
                    ),
                ]),
              ),
            ],
            const SizedBox(height: 24),
            _Blink(child: Text('TAP TO START', style: pixelText(22, C.orange))),
            const SizedBox(height: 16),
           ]),
          ),
        ),
      );
}

class _Blink extends StatefulWidget {
  final Widget child;
  const _Blink({required this.child});
  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c, builder: (_, c) => Opacity(opacity: _c.value < .6 ? 1 : 0, child: c), child: widget.child);
}

class _OverCard extends StatefulWidget {
  final int score, best, earned, climbed;
  final bool newBest;
  final VoidCallback onAgain, onHome;
  const _OverCard(
      {super.key,
      required this.score,
      required this.best,
      required this.newBest,
      required this.earned,
      this.climbed = 0,
      required this.onAgain,
      required this.onHome});
  @override
  State<_OverCard> createState() => _OverCardState();
}

class _OverCardState extends State<_OverCard> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();
  late Sprite _face = face('shut', 'o');

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() => _face = widget.newBest ? face('up', 'grin') : face('dot', widget.score > 0 ? 'smile' : 'frown'));
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = _c.value;
          final slide = Curves.easeOutBack.transform((t * 2.5).clamp(0, 1));
          final coins = (widget.earned * Curves.easeOut.transform(((t - .35) / .5).clamp(0, 1))).round();
          return Container(
            color: C.ink.withValues(alpha: .82 * (t * 4).clamp(0, 1)),
            alignment: Alignment.center,
            child: Transform.translate(
              offset: Offset(0, (1 - slide) * 300),
              child: Container(
                width: 280,
                decoration: const BoxDecoration(
                    color: C.white, boxShadow: [BoxShadow(color: C.orange, offset: Offset(8, 8))]),
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PixelArt(_face, size: 56),
                  const SizedBox(height: 16),
                  Text(widget.newBest ? 'NEW BEST!' : 'GAME OVER',
                      style: pixelText(22, widget.newBest ? C.blue : C.ink)),
                  const SizedBox(height: 8),
                  Text('${widget.score}', style: pixelText(48, C.orange)),
                  Text('BEST ${widget.best}', style: pixelText(12, C.ink, false)),
                  const SizedBox(height: 14),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    PixelArt(coinArt, size: 22, fps: 8),
                    const SizedBox(width: 8),
                    Text('+$coins', style: pixelText(20, C.ink)),
                  ]),
                  if (widget.climbed > 0) ...[
                    const SizedBox(height: 10),
                    Text('You climbed ${widget.climbed} place${widget.climbed == 1 ? '' : 's'}!',
                        style: pixelText(13, C.blue)),
                  ],
                  const SizedBox(height: 20),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    PixelButton('HOME', onTap: widget.onHome, color: C.ink, size: 13),
                    const SizedBox(width: 10),
                    PixelButton('AGAIN', onTap: widget.onAgain, size: 13),
                  ]),
                ]),
              ),
            ),
          );
        },
      );
}
