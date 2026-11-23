import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixel_arcade/api.dart';
import 'package:pixel_arcade/onboarding.dart';
import 'package:pixel_arcade/pixel.dart';
import 'package:pixel_arcade/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeApi extends Api {
  final calls = <String>[];
  final Object? error;
  final List<Object?> seq;
  final Duration wait;
  FakeApi({this.error, this.seq = const [], this.wait = Duration.zero});
  @override
  Future<Profile> createStudent(String name, int grade, {String? email, bool consent = false}) async {
    calls.add('$name|$grade|$email|$consent');
    if (wait > Duration.zero) await Future.delayed(wait);
    final e = calls.length <= seq.length ? seq[calls.length - 1] : error;
    if (e != null) throw e;
    return Profile(
        id: 's', name: name, grade: grade, coins: 0, face: 0, emailVerified: false,
        faces: const [0], streak: 0, bests: const {});
  }
}

Future<void> boot(WidgetTester t, FakeApi api, {VoidCallback? onDone}) async {
  SharedPreferences.setMockInitialValues({});
  await Store.init();
  await t.pumpWidget(MaterialApp(home: Onboarding(api: api, onDone: onDone ?? () {})));
  await t.pump(const Duration(seconds: 3)); // greeting finishes typing
}

Future<void> tapText(WidgetTester t, String s) async {
  await t.tap(find.text(s));
  await t.pump();
  await t.pump(const Duration(seconds: 1)); // pixel wipe
}

bool enabled(WidgetTester t, String label) =>
    t.widget<PixelButton>(find.widgetWithText(PixelButton, label)).onTap != null;

void main() {
  testWidgets("LET'S GO shows the name step", (t) async {
    await boot(t, FakeApi());
    await tapText(t, "LET'S GO");
    expect(find.text('What should I call you?'), findsOneWidget);
  });

  testWidgets('empty or blank name disables NEXT', (t) async {
    await boot(t, FakeApi());
    await tapText(t, "LET'S GO");
    expect(enabled(t, 'NEXT'), isFalse);
    await t.enterText(find.byType(TextField), '   ');
    await t.pump();
    expect(enabled(t, 'NEXT'), isFalse);
    await t.enterText(find.byType(TextField), 'Aarav');
    await t.pump();
    expect(enabled(t, 'NEXT'), isTrue);
  });

  testWidgets('class 5 then SKIP creates the student', (t) async {
    final api = FakeApi();
    var done = false;
    await boot(t, api, onDone: () => done = true);
    await tapText(t, "LET'S GO");
    await t.enterText(find.byType(TextField), ' Aarav ');
    await t.pump();
    await tapText(t, 'NEXT');
    await tapText(t, '5');
    await tapText(t, 'NEXT');
    await tapText(t, 'SKIP FOR NOW');
    expect(api.calls, ['Aarav|5|null|false']);
    expect(find.text("Awesome, Aarav! Let's level up!"), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(done, isTrue);
  });

  testWidgets('an email without consent keeps SAVE disabled', (t) async {
    await boot(t, FakeApi());
    await tapText(t, "LET'S GO");
    await t.enterText(find.byType(TextField), 'Aarav');
    await t.pump();
    await tapText(t, 'NEXT');
    await tapText(t, '5');
    await tapText(t, 'NEXT');
    await t.enterText(find.byType(TextField), 'mum@example.com');
    await t.pump();
    expect(enabled(t, 'SAVE'), isFalse);
    await t.tap(find.textContaining("I'm the parent/guardian"));
    await t.pump();
    expect(enabled(t, 'SAVE'), isTrue);
  });

  testWidgets('a network failure shows TRY AGAIN without crashing', (t) async {
    await boot(t, FakeApi(error: const ApiError(0, 'offline')));
    await tapText(t, "LET'S GO");
    await t.enterText(find.byType(TextField), 'Aarav');
    await t.pump();
    await tapText(t, 'NEXT');
    await tapText(t, '5');
    await tapText(t, 'NEXT');
    await tapText(t, 'SKIP FOR NOW');
    expect(find.text('TRY AGAIN'), findsOneWidget);
    expect(find.textContaining('no internet'), findsOneWidget);
  });

  Future<void> toCreate(WidgetTester t, {String name = 'Aarav'}) async {
    await tapText(t, "LET'S GO");
    await t.enterText(find.byType(TextField), name);
    await t.pump();
    await tapText(t, 'NEXT');
    await tapText(t, '5');
    await tapText(t, 'NEXT');
    await tapText(t, 'SKIP FOR NOW');
  }

  testWidgets('a 400 lets you go back, fix the name and resubmit', (t) async {
    final api = FakeApi(seq: [const ApiError(400, 'bad_name')]);
    await boot(t, api);
    await toCreate(t, name: 'Aarav');
    expect(find.text('TRY AGAIN'), findsNothing);
    expect(find.byTooltip('Back'), findsOneWidget);
    await tapText(t, 'CHANGE MY ANSWERS');
    expect(find.text('What should I call you?'), findsOneWidget);
    expect(find.text('Aarav'), findsOneWidget); // entered value kept
    await t.enterText(find.byType(TextField), 'Aarush');
    await t.pump();
    await tapText(t, 'NEXT');
    await tapText(t, 'NEXT');
    await tapText(t, 'SKIP FOR NOW');
    expect(api.calls, ['Aarav|5|null|false', 'Aarush|5|null|false']);
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('email_in_use returns to the email step', (t) async {
    await boot(t, FakeApi(error: const ApiError(409, 'email_in_use')));
    await toCreate(t);
    expect(find.textContaining('already has a LevelUp account'), findsOneWidget);
    await tapText(t, 'CHANGE EMAIL');
    expect(find.text('SKIP FOR NOW'), findsOneWidget);
  });

  testWidgets('double-tapping TRY AGAIN creates once', (t) async {
    final api = FakeApi(seq: [const ApiError(0, 'offline')], wait: const Duration(milliseconds: 500));
    await boot(t, api);
    await toCreate(t);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('TRY AGAIN'), findsOneWidget);
    final f = find.text('TRY AGAIN');
    await t.tap(f);
    await t.tap(f, warnIfMissed: false);
    await t.pump(const Duration(seconds: 1));
    expect(api.calls.length, 2); // first attempt + exactly one retry
    await t.pump(const Duration(seconds: 3));
  });

  testWidgets('TRY AGAIN after offline succeeds and reaches done', (t) async {
    final api = FakeApi(seq: [const ApiError(0, 'offline')]);
    var done = false;
    await boot(t, api, onDone: () => done = true);
    await toCreate(t);
    await tapText(t, 'TRY AGAIN');
    expect(find.text("Awesome, Aarav! Let's level up!"), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(done, isTrue);
  });
}
