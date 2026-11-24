import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/main.dart';
import 'package:pixel_arcade/save_progress.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Profile prof({bool verified = false, int grade = 5}) => Profile(
    id: 's', name: 'Aarav', grade: grade, coins: 42, face: 0, emailVerified: verified,
    faces: const [0], streak: 0, bests: const {});

class FakeApi extends Api {
  final Profile p;
  final calls = <String>[];
  final Map<String, Object> fail; // method -> error
  FakeApi(this.p, {this.fail = const {}});
  Future<T> _do<T>(String m, T v) async {
    calls.add(m);
    if (fail[m] != null) throw fail[m]!;
    return v;
  }

  @override
  Future<Profile> me() => _do('me', Store.profile = p);
  @override
  Future<void> flushQueue() => _do('flush', null);
  @override
  Future<Profile> update({String? name, int? grade, int? face}) =>
      _do(face != null ? 'update(face: $face)' : 'update(grade: $grade)', Store.profile = prof(grade: grade ?? p.grade));
  @override
  Future<({int won, int? rank})> claimRewards() => _do('rewards', (won: 0, rank: null));
  @override
  Future<ChestResult> claimChest() async {
    await _do('chest', null);
    Store.setCoins(Store.coins.value + 30);
    return ChestResult(30, Store.coins.value, '2026-11-23', 2);
  }

  @override
  Future<Profile> buyFace(int face) async {
    calls.add('buy:$face');
    if (fail['buy'] != null) throw fail['buy']!;
    Store.setCoins(Store.coins.value - 50);
    return Store.profile = Profile(
        id: 's', name: 'Aarav', grade: p.grade, coins: Store.coins.value, face: 0,
        emailVerified: false, faces: [0, face], streak: 0, bests: const {});
  }

  @override
  Future<void> sendCode(String email, String purpose) => _do('send:$purpose', null);
  @override
  Future<Profile> verify(String email, String code, String purpose) =>
      _do('verify:$purpose', Store.profile = prof(verified: true));
}

Future<void> boot(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(1080, 6000);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  await Store.init();
  await t.pumpWidget(MaterialApp(home: home));
  await t.pump(const Duration(seconds: 2));
}

void main() {
  signedInTest();
  testWidgets('unverified profile shows the banner, sections and header', (t) async {
    await boot(t, Home(api: FakeApi(prof())));
    expect(find.text('Hi, Aarav!'), findsOneWidget);
    expect(find.text('CLASS 5'), findsOneWidget);
    expect(find.text('Save your progress ✦'), findsOneWidget);
    for (final s in ['MATHS', 'ENGLISH', 'SCIENCE', 'GK']) {
      expect(find.text(s), findsOneWidget);
    }
  });

  testWidgets('the Settings gear is a labelled 48px button', (t) async {
    await boot(t, Home(api: FakeApi(prof())));
    final sem = t.ensureSemantics();
    final gear = find.bySemanticsLabel('Settings');
    expect(t.getSize(gear), const Size(48, 48));
    expect(t.getSemantics(gear).flagsCollection.isButton, isTrue);
    t.semantics.tap(find.semantics.byLabel('Settings')); // screen-reader double-tap
    await t.pumpAndSettle();
    expect(find.text('SETTINGS'), findsOneWidget);
    sem.dispose();
  });

  testWidgets('verified profile hides the banner', (t) async {
    await boot(t, Home(api: FakeApi(prof(verified: true))));
    expect(find.text('Save your progress ✦'), findsNothing);
  });

  testWidgets('launch syncs coins and flushes the queue; offline is silent', (t) async {
    final api = FakeApi(prof());
    await boot(t, Home(api: api));
    expect(api.calls, ['me', 'flush']);
    expect(Store.coins.value, 42);
    await boot(t, Home(api: FakeApi(prof(), fail: {'me': Exception('offline')})));
  });

  testWidgets('class pill picks a class and calls update(grade: 8)', (t) async {
    final api = FakeApi(prof());
    await boot(t, Home(api: api));
    await t.tap(find.text('CLASS 5'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('8')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(api.calls, contains('update(grade: 8)'));
    expect(find.text('CLASS 8'), findsOneWidget);
  });

  testWidgets('409 on verify offers LOG IN INSTEAD, which logs in', (t) async {
    final api = FakeApi(prof(), fail: {'verify:verify': const ApiError(409, 'email_in_use')});
    await boot(t, SaveProgress(api: api));
    await t.enterText(find.byType(TextField), 'a@b.com');
    await t.tap(find.byKey(const ValueKey('consent')));
    await t.pump();
    await t.tap(find.text('SEND CODE'));
    await t.pump();
    await t.enterText(find.byType(TextField), '123456');
    await t.pump();
    await t.tap(find.text('VERIFY'));
    await t.pump();
    expect(find.text('This email already has a LevelUp account'), findsOneWidget);
    await t.tap(find.text('LOG IN INSTEAD'));
    await t.pump();
    await t.enterText(find.byType(TextField), '654321');
    await t.pump();
    await t.tap(find.text('VERIFY'));
    await t.pump();
    expect(api.calls, ['send:verify', 'verify:verify', 'send:login', 'verify:login']);
    expect(find.text('Welcome back!'), findsOneWidget);
  });

  Future<void> sendFromEmailStep(WidgetTester t, FakeApi api) async {
    await boot(t, SaveProgress(api: api));
    await t.enterText(find.byType(TextField), 'a@b.com');
    await t.tap(find.byKey(const ValueKey('consent')));
    await t.pump();
    await t.tap(find.text('SEND CODE'));
    await t.pump();
  }

  testWidgets('409 already on sendCode offers LOG IN INSTEAD on the email step', (t) async {
    final api = FakeApi(prof(), fail: {'send:verify': const ApiError(409, 'email_in_use')});
    await sendFromEmailStep(t, api);
    expect(find.text('This email already has a LevelUp account'), findsOneWidget);
    await t.tap(find.text('LOG IN INSTEAD'));
    await t.pump();
    expect(find.text('VERIFY'), findsOneWidget); // moved on to the code step
    await t.enterText(find.byType(TextField), '654321');
    await t.pump();
    await t.tap(find.text('VERIFY'));
    await t.pump();
    expect(api.calls, ['send:verify', 'send:login', 'verify:login']);
    expect(find.text('Welcome back!'), findsOneWidget);
  });

  testWidgets('409 with a holder names whose account it is', (t) async {
    await sendFromEmailStep(
        t, FakeApi(prof(), fail: {'send:verify': const ApiError(409, 'email_in_use', 'Aarav')}));
    expect(find.text("This email is used by Aarav's account."), findsOneWidget);
    expect(find.text('LOG IN INSTEAD'), findsOneWidget);
  });

  testWidgets('chest dialog claims through the server; offline shows the friendly line', (t) async {
    final api = FakeApi(prof());
    await boot(t, ChestDialog(api: api));
    Store.profile = prof();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: ChestDialog(api: api)));
    await t.tap(find.text('OPEN'));
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(api.calls, ['chest']);
    expect(find.text('+30'), findsOneWidget);
    expect(Store.coins.value, 30);
    final off = FakeApi(prof(), fail: {'chest': Exception('offline')});
    await boot(t, ChestDialog(api: off));
    Store.profile = prof();
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(home: ChestDialog(api: off)));
    await t.tap(find.text('OPEN'));
    await t.pump();
    await t.pump();
    expect(find.text('Connect to the internet to open the chest'), findsOneWidget);
  });

  testWidgets('faces roll buys on the server; offline keeps coins and shows a message', (t) async {
    final api = FakeApi(prof());
    await boot(t, FacesPage(api: api));
    Store.profile = prof();
    Store.setCoins(60);
    await t.pump();
    await t.tap(find.text('OPEN 50'));
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(api.calls.first.startsWith('buy:'), true);
    expect(api.calls.last.startsWith('update(face:'), true); // new face is picked on the server too
    expect(Store.coins.value, 10);
    final off = FakeApi(prof(), fail: {'buy': Exception('offline')});
    await boot(t, FacesPage(api: off));
    Store.profile = prof();
    Store.setCoins(60);
    await t.pump();
    await t.tap(find.text('OPEN 50'));
    await t.pump();
    await t.pump();
    expect(find.text('Connect to the internet to get a face'), findsOneWidget);
    expect(Store.coins.value, 60);
  });

  testWidgets('503 mail_unavailable shows the friendly copy', (t) async {
    await sendFromEmailStep(t, FakeApi(prof(), fail: {'send:verify': const ApiError(503, 'mail_unavailable')}));
    expect(find.text("Saving progress isn't available yet — please try later."), findsOneWidget);
  });
}

class _Api401 extends FakeApi {
  _Api401() : super(prof());
  @override
  Future<Profile> me() async {
    await Store.signOut();
    throw const ApiError(401, 'unauthorized');
  }
}

void signedInTest() {
  testWidgets('a 401 on launch clears the session and shows onboarding, queue kept', (t) async {
    SharedPreferences.setMockInitialValues({'token': 'old'});
    await Store.init();
    Store.queueRun({'runId': 'r1'});
    Api.i = _Api401();
    await t.pumpWidget(const App());
    await t.pump(const Duration(seconds: 3));
    expect(Store.signedIn.value, false);
    expect(Store.token, isNull);
    expect(find.byType(Home), findsNothing);
    expect(find.textContaining("I'm Pixi"), findsOneWidget);
    expect(Store.peekQueue(), hasLength(1));
  });
}
