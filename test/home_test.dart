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
      _do('update(grade: $grade)', Store.profile = prof(grade: grade ?? p.grade));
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
