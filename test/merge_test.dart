import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/games/flip.dart';
import 'package:pixel_arcade/games/merge.dart';
import 'package:pixel_arcade/games/pairs.dart';
import 'package:pixel_arcade/games/slide.dart';
import 'package:pixel_arcade/games/sweep.dart';
import 'package:pixel_arcade/kit.dart';
import 'package:pixel_arcade/pixel.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('mergeRow slides and merges toward index 0', () {
    expect(mergeRow([1, 1, 0, 0]).$1, [2, 0, 0, 0]);
    expect(mergeRow([1, 1, 1, 1]).$1, [2, 2, 0, 0]);
    expect(mergeRow([0, 2, 2, 2]).$1, [3, 2, 0, 0]);
    expect(mergeRow([2, 0, 2, 0]).$1, [3, 0, 0, 0]);
    expect(mergeRow([1, 2, 1, 2]).$1, [1, 2, 1, 2]);
    expect(mergeRow([11, 11, 0, 0]).$1, [11, 11, 0, 0]);
    expect(mergeRow([0, 1, 0, 1]).$2, [-1, 0, -1, 0]);
    expect(mergeRow([3, 3, 2, 2]).$2, [0, 0, 1, 1]);
  });

  test('icons are 16x16 in every frame', () {
    for (final icon in [mergeIcon, sweepIcon, slideIcon, flipIcon, pairsIcon]) {
      expect((icon.w, icon.h), (16, 16));
      expect(icon.frames.length, greaterThanOrEqualTo(2));
      for (final f in icon.frames) {
        expect(f.every((p) => p.$1 < 16 && p.$2 < 16), isTrue);
      }
    }
    expect(mergeTiers.length, 11);
  });

  // Smoke test: every game survives several seconds of random taps and swipes.
  testWidgets('puzzle games run without errors', (tester) async {
    tester.view.physicalSize = const Size(400, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    final makers = <GameWidget Function(GameCtl)>[
      MergeGame.new, SweepGame.new, SlideGame.new, FlipGame.new, PairsGame.new
    ];
    final rng = Random(1);
    for (final make in makers) {
      await tester.pumpWidget(MaterialApp(home: make(GameCtl(faceAt(0)))));
      for (var i = 0; i < 200; i++) {
        final at = Offset(rng.nextDouble() * 400, rng.nextDouble() * 760);
        if (i % 3 == 0) {
          await tester.dragFrom(at, Offset((rng.nextDouble() - .5) * 240, (rng.nextDouble() - .5) * 240));
        } else if (i % 7 == 0) {
          // long press (flag in Sweep)
          final g = await tester.startGesture(at);
          await tester.pump(const Duration(milliseconds: 450));
          await g.up();
        } else {
          await tester.tapAt(at);
        }
        await tester.pump(const Duration(milliseconds: 90));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    }
  });
}
