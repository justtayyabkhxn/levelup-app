import 'dart:io';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/settings.dart';
import 'package:pixel_arcade/sound.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudio implements AudioBackend {
  final log = <String>[];
  @override
  Future<void> init() async {}
  @override
  void playSfx(String name, double vol, double pitch) => log.add('sfx:$name:$vol');
  @override
  void startMusic(String track, double vol) => log.add('start:$track:$vol');
  @override
  void stopMusic({required bool fade}) => log.add(fade ? 'fade' : 'stop');
  @override
  void setMusicVolume(double v) => log.add('vol:$v');
  @override
  void pause(bool p) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('master off stops playing music at once; on resumes it', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    final a = FakeAudio();
    Sfx.useBackend(a);
    Sfx.music('maths');
    expect(a.log, ['fade', 'start:maths:0.6']);
    a.log.clear();

    Store.soundOn = false;
    Sfx.applySettings();
    expect(a.log.first, 'stop'); // immediate, not a fade
    Sfx.play('coin');
    Sfx.music('home'); // silent while off
    expect(a.log.where((l) => l.startsWith('start') || l.startsWith('sfx')), isEmpty);

    a.log.clear();
    Store.soundOn = true;
    Sfx.applySettings();
    expect(a.log, contains('start:home:0.6'));
  });

  test('a track that failed to start is retried by the next music() call', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    final a = FakeAudio();
    Sfx.useBackend(a);
    Sfx.music('home');
    Sfx.music('home');
    expect(a.log.where((l) => l.startsWith('start')), ['start:home:0.6']); // already playing
    Sfx.musicFailed('home'); // what the backend reports when the load throws
    Sfx.music('home');
    expect(a.log.where((l) => l.startsWith('start')), ['start:home:0.6', 'start:home:0.6']);
  });

  test('sfx volume scales effects; music volume applies live', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    final a = FakeAudio();
    Sfx.useBackend(a);
    Store.sfxVol = .5;
    Sfx.play('coin', vol: .5);
    expect(a.log, ['sfx:coin:0.25']);
    Store.musicVol = .3;
    Sfx.applySettings();
    expect(a.log.last, 'vol:0.3');
  });

  test('values persist across a new Store.init()', () async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Store.soundOn = false;
    Store.musicVol = .3;
    Store.sfxVol = .9;
    await pumpEventQueue(); // let the writes reach the platform store
    SharedPreferences.resetStatic(); // drop the cached instance: read what was really saved
    await Store.init();
    expect((Store.soundOn, Store.musicVol, Store.sfxVol), (false, .3, .9));
  });

  test('the version shown in Settings matches pubspec.yaml', () {
    final m = RegExp(r'^version:\s*([^+\s]+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync());
    expect(appVersion, m!.group(1));
  });

  test('old sound/music bools migrate', () async {
    SharedPreferences.setMockInitialValues({'sound': false, 'music': false});
    await Store.init();
    expect(Store.soundOn, false);
    expect(Store.musicVol, 0);
    expect(Store.sfxVol, .8);
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    expect((Store.soundOn, Store.musicVol), (true, .6));
  });

  testWidgets('Settings: 48px tap targets, labelled switches and sliders', (t) async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Sfx.useBackend(FakeAudio());
    final sem = t.ensureSemantics();
    await t.pumpWidget(const MaterialApp(home: SettingsPage()));
    await expectLater(t, meetsGuideline(androidTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    expect(t.getSemantics(find.bySemanticsLabel('Back')).flagsCollection.isButton, isTrue);
    final music = t.getSemantics(find.bySemanticsLabel('MUSIC'));
    expect((music.value, music.increasedValue, music.decreasedValue), ('60%', '70%', '50%'));
    t.semantics.performAction(find.semantics.byLabel('MUSIC'), SemanticsAction.increase);
    expect(Store.musicVol, closeTo(.7, 1e-9));
    expect(t.getSemantics(find.bySemanticsLabel('SOUND')).flagsCollection.isToggled, Tristate.isTrue);
    sem.dispose();
  });

  testWidgets('screen-reader taps work on Back, SOUND and HAPTICS', (t) async {
    SharedPreferences.setMockInitialValues({});
    await Store.init();
    Sfx.useBackend(FakeAudio());
    final sem = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
            onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const SettingsPage())),
            child: const Text('open')),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    t.semantics.tap(find.semantics.byLabel('SOUND'));
    await t.pump();
    expect(Store.soundOn, isFalse);
    t.semantics.tap(find.semantics.byLabel('HAPTICS'));
    await t.pump();
    expect(Store.haptics, isFalse);
    t.semantics.tap(find.semantics.byLabel('Back'));
    await t.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    sem.dispose();
  });
}
