// Shared bits of the learning engines: wrapped text, hearts, miss note.
import 'dart:math';

import 'package:flutter/material.dart';

import '../kit.dart';
import '../pixel.dart';
import 'rounds.dart';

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
void missNote(Px p, String answer, String? e, double y, double h) {
  fitText(p, e == null || e.isEmpty ? 'ANSWER: $answer' : 'ANSWER: $answer\n$e', 3, y, 42, h,
      maxSize: 1.8, color: C.orange);
}

/// Rounds per run: 20, or fewer if the server sent fewer.
int runLength(List<Round> rounds) => min(20, rounds.length);
