// Shared bits of the learning engines: question loading, wrapped text, hearts.
import 'dart:math';

import 'package:flutter/material.dart';

import '../api.dart';
import '../kit.dart';
import '../pixel.dart';
import 'question.dart';

/// Loads the game's questions through [Api.i], then hands them to [engine].
class LearnGame extends GameWidget {
  final String id;
  final Widget Function(GameCtl ctl, List<Question> qs) engine;
  const LearnGame(super.ctl, this.id, this.engine, {super.key});
  @override
  State<LearnGame> createState() => _LearnGameState();
}

class _LearnGameState extends State<LearnGame> {
  List<Question>? qs;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Api.i.questions(widget.id);
      if (list.isEmpty) throw const ApiError(0, 'offline');
      if (mounted) setState(() => qs = list);
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e is ApiError && e.status == 0
          ? 'Connect to the internet once to download questions'
          : 'Could not load questions. Try again later.');
      widget.ctl.end(delayMs: 2200); // no score; the shell shows game over
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = qs;
    if (q != null) return widget.engine(widget.ctl, q);
    final msg = error ?? 'Loading questions…';
    return PixelStage(
      ctl: widget.ctl,
      cols: 48,
      paint: (p) => fitText(p, msg, 4, p.rows / 2 - 8, 40, 16,
          maxSize: 2.4, color: error == null ? C.white : C.orange),
    );
  }
}

final _heart =
    Sprite.rows(['.oo.oo.', 'ooooooo', 'ooooooo', '.ooooo.', '..ooo..', '...o...']);

/// [total] hearts with the first [left] lit.
void hearts(Px p, int left, int total, double x, double y) {
  for (var i = 0; i < total; i++) {
    p.sprite(_heart, x + i * 8.5, y,
        scale: 1, tint: i < left ? null : const Color(0xFF3A3A3A));
  }
}

final _fit = <String, double>{};

/// Word-wrapped text centred in the box (x, y, w, h cells); shrinks from [max]
/// until it fits, so long kid-facing prompts always show in full.
void fitText(Px p, String s, double x, double y, double w, double h,
    {double maxSize = 4.5, double minSize = 1.3, Color color = C.white}) {
  TextPainter lay(double size) => TextPainter(
      text: TextSpan(text: s, style: pixelText(size * p.cs, color)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr)
    ..layout(maxWidth: w * p.cs);
  final key = '$s|$w|$h|$maxSize|${p.cs}';
  var size = _fit[key];
  var tp = size == null ? null : lay(size);
  if (tp == null) {
    size = maxSize;
    tp = lay(size);
    while (tp!.height > h * p.cs && size! > minSize) {
      size = max(minSize, size - .2);
      tp = lay(size);
    }
    if (_fit.length > 300) _fit.clear();
    _fit[key] = size!;
  }
  tp.paint(p.c, Offset(x * p.cs, y * p.cs + (h * p.cs - tp.height) / 2));
}

/// "ANSWER: x" plus the explanation, shown for a moment after a miss.
void missNote(Px p, Question q, double y, double h) {
  final e = q.explanation;
  fitText(p, e == null || e.isEmpty ? 'ANSWER: ${q.answer}' : 'ANSWER: ${q.answer}\n$e', 3, y,
      42, h,
      maxSize: 1.8, color: C.orange);
}

/// Questions per run: 20, or fewer if the server sent fewer.
int runLength(List<Question> qs) => min(20, qs.length);
