// Pixel engine: four inks on a hard grid. Sprites from ASCII rows, drawn as
// crisp rects. PixelArt builds in pixel by pixel, plays frames and pixelates
// (2 -> 4 -> 8 -> 8 -> 4 -> 2 -> full) whenever its sprite changes.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'sound.dart';

class C {
  static const orange = Color(0xFFFF5B14);
  static const ink = Color(0xFF0D0D0D);
  static const ink2 = Color(0xFF181818); // raised surface
  static const line = Color(0xFF232323); // grid lines
  static const white = Color(0xFFFFFFFF);
  static const blue = Color(0xFF2E6BFF);
  static const green = Color(0xFF2FBF71); // matched pairs
}

typedef P = (int x, int y, Color c);

Color? inkOf(String ch) => switch (ch) {
      'o' => C.orange,
      'k' => C.ink,
      'w' => C.white,
      'b' => C.blue,
      _ => null,
    };

class Sprite {
  final int w, h;
  final List<List<P>> frames;
  const Sprite(this.w, this.h, this.frames);

  /// One frame from ASCII rows. o=orange k=ink w=white b=blue, anything else empty.
  factory Sprite.rows(List<String> rows) => Sprite.art([rows]);

  /// Several frames, each a list of ASCII rows of equal size.
  factory Sprite.art(List<List<String>> frames) {
    final h = frames.first.length, w = frames.first.first.length;
    return Sprite(w, h, [
      for (final rows in frames)
        [
          for (var y = 0; y < rows.length; y++)
            for (var x = 0; x < rows[y].length; x++)
              if (inkOf(rows[y][x]) case final c?) (x, y, c),
        ]
    ]);
  }

  /// Same shape, every pixel recoloured.
  Sprite tint(Color c) => Sprite(w, h, [
        for (final f in frames) [for (final p in f) (p.$1, p.$2, c)]
      ]);
}

/// Mosaic of one frame at block size [b]: each block takes its most common
/// colour, and stays empty if under a third filled.
List<P> mosaic(Sprite s, int frame, int b) {
  final f = s.frames[frame % s.frames.length];
  if (b <= 1) return f;
  final blocks = <int, Map<Color, int>>{};
  for (final p in f) {
    final m = blocks.putIfAbsent((p.$1 ~/ b) * 4096 + p.$2 ~/ b, () => {});
    m[p.$3] = (m[p.$3] ?? 0) + 1;
  }
  final out = <P>[];
  blocks.forEach((k, m) {
    final total = m.values.fold(0, (a, v) => a + v);
    if (total * 3 < b * b) return;
    final c = m.entries.reduce((a, e) => e.value > a.value ? e : a).key;
    final bx = k ~/ 4096 * b, by = k % 4096 * b;
    for (var y = by; y < min(by + b, s.h); y++) {
      for (var x = bx; x < min(bx + b, s.w); x++) {
        out.add((x, y, c));
      }
    }
  });
  return out;
}

double backOut(double t, [double s = 3]) {
  final u = t - 1;
  return 1 + (s + 1) * u * u * u + s * u * u;
}

final _crisp = Paint()..isAntiAlias = false;

/// Paints pixels into [dst]. [build] maps a pixel to its build-in scale (0..1+).
void paintPixels(Canvas c, List<P> px, int w, int h, Rect dst,
    {bool invert = false, double Function(int x, int y)? build, double opacity = 1}) {
  final cw = dst.width / w, ch = dst.height / h;
  for (final p in px) {
    var col = p.$3;
    if (invert && col == C.orange) col = C.white;
    if (opacity < 1) col = col.withValues(alpha: col.a * opacity);
    _crisp.color = col;
    final r = Rect.fromLTWH(dst.left + p.$1 * cw, dst.top + p.$2 * ch, cw + .4, ch + .4);
    final s = build == null ? 1.0 : build(p.$1, p.$2);
    if (s <= 0) continue;
    c.drawRect(s == 1 ? r : Rect.fromCenter(center: r.center, width: r.width * s, height: r.height * s), _crisp);
  }
}

/// Renders a sprite: builds in on first show, loops frames at [fps], and
/// pixelate-morphs whenever [sprite] changes.
class PixelArt extends StatefulWidget {
  final Sprite sprite;
  final double size;
  final double fps;
  final bool invert;
  final bool build;

  /// Pixelate between sprites on change (off for instant swaps like blinks).
  final bool morph;
  const PixelArt(this.sprite,
      {super.key,
      this.size = 64,
      this.fps = 3,
      this.invert = false,
      this.build = true,
      this.morph = true});

  @override
  State<PixelArt> createState() => _PixelArtState();
}

class _PixelArtState extends State<PixelArt> with SingleTickerProviderStateMixin {
  late final AnimationController _build;
  final int _seed = Random().nextInt(1 << 30);
  Timer? _frames, _morph;
  int _frame = 0;
  List<P>? _override; // mosaic step during a morph

  @override
  void initState() {
    super.initState();
    final n = widget.sprite.frames.first.length;
    _build = AnimationController(
        vsync: this, duration: Duration(milliseconds: min(n * 12, 700) + 260));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final still = MediaQuery.of(context).disableAnimations || !widget.build;
      still ? _build.value = 1 : _build.forward();
      _startFrames(still);
    });
  }

  void _startFrames(bool still) {
    _frames?.cancel();
    if (still || widget.sprite.frames.length < 2 || widget.fps <= 0) return;
    _frames = Timer.periodic(Duration(milliseconds: (1000 / widget.fps).round()), (_) {
      if (mounted && _override == null) setState(() => _frame++);
    });
  }

  @override
  void didUpdateWidget(PixelArt old) {
    super.didUpdateWidget(old);
    if (identical(old.sprite, widget.sprite)) return;
    _morph?.cancel();
    if (!widget.morph || MediaQuery.of(context).disableAnimations) {
      setState(() => _override = null);
      return;
    }
    final a = old.sprite, b = widget.sprite, fa = _frame;
    final steps = [
      () => mosaic(a, fa, 2), () => mosaic(a, fa, 4), () => mosaic(a, fa, 8),
      () => mosaic(b, 0, 8), () => mosaic(b, 0, 4), () => mosaic(b, 0, 2),
    ];
    var i = 0;
    _frame = 0;
    setState(() => _override = steps[0]());
    _morph = Timer.periodic(const Duration(milliseconds: 48), (t) {
      if (!mounted) return t.cancel();
      i++;
      setState(() => _override = i < steps.length ? steps[i]() : null);
      if (i >= steps.length) t.cancel();
    });
    _startFrames(false);
  }

  @override
  void dispose() {
    _frames?.cancel();
    _morph?.cancel();
    _build.dispose();
    super.dispose();
  }

  double _scale(int x, int y) {
    final t = _build.value;
    if (t >= 1) return 1;
    // stable random rank per pixel, 0..1
    final r = ((x * 73856093 ^ y * 19349663 ^ _seed) & 0xFFFF) / 0xFFFF;
    final total = _build.duration!.inMilliseconds.toDouble();
    final local = ((t * total) - r * (total - 260)) / 260;
    return local <= 0 ? 0 : backOut(local.clamp(0, 1));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sprite;
    final aspect = s.h / s.w;
    return SizedBox(
      width: widget.size,
      height: widget.size * aspect,
      child: AnimatedBuilder(
        animation: _build,
        builder: (_, _) => CustomPaint(
          painter: _ArtPainter(
              _override ?? s.frames[_frame % s.frames.length], s.w, s.h, widget.invert,
              _build.value < 1 ? _scale : null),
        ),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  final List<P> px;
  final int w, h;
  final bool invert;
  final double Function(int, int)? build;
  _ArtPainter(this.px, this.w, this.h, this.invert, this.build);
  @override
  void paint(Canvas c, Size s) =>
      paintPixels(c, px, w, h, Offset.zero & s, invert: invert, build: build);
  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

// ---------------------------------------------------------------- faces

const eyes = ['dot', 'up', 'shut', 'wink', 'wide', 'side'];
const mouths = ['smile', 'flat', 'frown', 'open', 'o', 'grin'];
final _faceCache = <String, Sprite>{};

/// 9 x 9 square face. 36 moods = 6 eyes x 6 mouths.
Sprite face(String eye, String mouth, [Color color = C.orange]) =>
    _faceCache.putIfAbsent('$eye$mouth${color.toARGB32()}', () {
      final px = <(int, int)>[];
      for (var i = 0; i < 9; i++) {
        px.addAll([(i, 0), (i, 8), (0, i), (8, i)]);
      }
      px.addAll(switch (eye) {
        'up' => [(1, 3), (2, 2), (3, 3), (5, 3), (6, 2), (7, 3)],
        'shut' => [(2, 3), (3, 3), (5, 3), (6, 3)],
        'wink' => [(2, 3), (5, 3), (6, 3), (7, 3)],
        'wide' => [(2, 2), (3, 2), (2, 3), (3, 3), (5, 2), (6, 2), (5, 3), (6, 3)],
        'side' => [(3, 3), (7, 3)],
        _ => [(2, 3), (6, 3)],
      });
      px.addAll(switch (mouth) {
        'flat' => [(3, 6), (4, 6), (5, 6)],
        'frown' => [(3, 5), (4, 5), (5, 5), (2, 6), (6, 6)],
        'open' => [(3, 5), (4, 5), (5, 5), (3, 6), (4, 6), (5, 6)],
        'o' => [(4, 5), (3, 6), (5, 6), (4, 7)],
        'grin' => [(2, 5), (3, 5), (4, 5), (5, 5), (6, 5), (3, 6), (4, 6), (5, 6)],
        _ => [(2, 5), (6, 5), (3, 6), (4, 6), (5, 6)],
      });
      return Sprite(9, 9, [
        [for (final p in px.toSet()) (p.$1, p.$2, color)]
      ]);
    });

/// Face by collection index 0..35.
Sprite faceAt(int i, [Color color = C.orange]) => face(eyes[i ~/ 6 % 6], mouths[i % 6], color);

// ---------------------------------------------------------------- shared art

final coinArt = Sprite.art([
  ['..ooo..', '.ooooo.', 'oowoooo', 'oowoooo', 'ooooooo', '.ooooo.', '..ooo..'],
  ['...o...', '..ooo..', '..wwo..', '..woo..', '..ooo..', '..ooo..', '...o...'],
  ['...o...', '...o...', '...o...', '...o...', '...o...', '...o...', '...o...'],
  ['...o...', '..ooo..', '..oow..', '..oow..', '..ooo..', '..ooo..', '...o...'],
]);
final heartArt =
    Sprite.rows(['.oo.oo.', 'ooooooo', 'ooooooo', '.ooooo.', '..ooo..', '...o...']);
final starArt = Sprite.rows(
    ['...b...', '...b...', 'bbbbbbb', '.bbbbb.', '..bbb..', '.bb.bb.', '.b...b.']);
final arrowArt = Sprite.rows(['..o..', '.o...', 'ooooo', '.o...', '..o..']);
final chestArt = Sprite.art([
  [
    '................', '................', '................', '................',
    '..oooooooooooo..', '.oooooooooooooo.', '.oooooowwoooooo.', '.kkkkkkwwkkkkkk.',
    '.oooooowwoooooo.', '.oooooooooooooo.', '.oooooooooooooo.', '.oooooooooooooo.',
    '.oooooooooooooo.', '..oooooooooooo..', '................', '................',
  ],
  [
    '.......b........', '..b.........b...', '.....b..b.......', '..oooooooooooo..',
    '.oooooooooooooo.', '.ooooooooooooo..', '................', '.kkkkkkwwkkkkkk.',
    '.owwwwwwwwwwwwo.', '.oooooooooooooo.', '.oooooooooooooo.', '.oooooooooooooo.',
    '.oooooooooooooo.', '..oooooooooooo..', '................', '................',
  ],
]);

// ---------------------------------------------------------------- UI bits

const font = 'Mono';

/// Nothing-style type: dot-matrix Doto (round dots) for display sizes,
/// Space Mono for small labels.
TextStyle pixelText(double size, [Color color = C.white, bool bold = true]) {
  if (size >= 18) {
    return TextStyle(
        fontFamily: 'Doto',
        fontSize: size * 1.2,
        color: color,
        fontVariations: const [FontVariation('wght', 900), FontVariation('ROND', 100)],
        height: 1,
        letterSpacing: 1);
  }
  return TextStyle(
      fontFamily: font,
      fontSize: size * .92,
      color: color,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
      height: 1.2,
      letterSpacing: 1.2);
}

/// Chunky button with a hard pixel shadow that the face presses into.
class PixelButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final Color color, text;
  final Widget? icon;
  final double size;
  const PixelButton(this.label,
      {super.key,
      this.onTap,
      this.color = C.orange,
      this.text = C.white,
      this.icon,
      this.size = 16});
  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final d = _down ? 4.0 : 0.0;
    return GestureDetector(
      onTapDown: (_) {
        if (widget.onTap != null) Sfx.play('click');
        setState(() => _down = true);
      },
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap?.call();
      },
      child: Container(
        padding: const EdgeInsets.only(bottom: 4, right: 4),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 60),
          transform: Matrix4.translationValues(d, d, 0),
          decoration: BoxDecoration(
            color: widget.onTap == null ? C.line : widget.color,
            boxShadow: [
              if (!_down) BoxShadow(color: widget.color == C.white ? C.orange : C.white, offset: const Offset(4, 4)),
            ],
          ),
          padding: EdgeInsets.symmetric(horizontal: widget.size * 1.2, vertical: widget.size * .7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (widget.icon != null) ...[widget.icon!, SizedBox(width: widget.size * .5)],
            Text(widget.label, style: pixelText(widget.size, widget.text)),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- transition

/// Page transition: orange pixels cover the old screen in random order, then
/// clear off the new one.
class PixelRoute<T> extends PageRouteBuilder<T> {
  PixelRoute(WidgetBuilder builder)
      : super(
          transitionDuration: const Duration(milliseconds: 560),
          reverseTransitionDuration: const Duration(milliseconds: 560),
          pageBuilder: (c, _, _) => builder(c),
          transitionsBuilder: (c, a, _, child) => AnimatedBuilder(
            animation: a,
            builder: (_, _) => Stack(fit: StackFit.expand, children: [
              Opacity(opacity: a.value >= .5 ? 1 : 0, child: child),
              IgnorePointer(child: CustomPaint(painter: _WipePainter(a.value))),
            ]),
          ),
        ) {
    Sfx.play('whoosh');
  }

  @override
  bool didPop(T? result) {
    Sfx.play('whoosh');
    return super.didPop(result);
  }
}

class _WipePainter extends CustomPainter {
  final double t;
  _WipePainter(this.t);
  static final _rank = List.generate(4096, (i) => Random(i * 7919).nextDouble());
  @override
  void paint(Canvas c, Size s) {
    if (t <= 0 || t >= 1) return;
    final cover = t < .5 ? t * 2 : (1 - t) * 2; // 0..1..0
    const cols = 18;
    final cs = s.width / cols;
    final rows = (s.height / cs).ceil();
    final p = Paint()..isAntiAlias = false;
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final r = _rank[(y * cols + x) % 4096] * .7;
        final k = ((cover * 1.3 - r) / .3).clamp(0.0, 1.0);
        if (k <= 0) continue;
        p.color = (x + y) % 5 == 0 ? C.white : C.orange;
        final cell = Rect.fromLTWH(x * cs, y * cs, cs + .5, cs + .5);
        c.drawRect(Rect.fromCenter(center: cell.center, width: cell.width * k, height: cell.height * k), p);
      }
    }
  }

  @override
  bool shouldRepaint(_WipePainter o) => o.t != t;
}
