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
  FakeApi({this.error});
  @override
  Future<Profile> createStudent(String name, int grade, {String? email, bool consent = false}) async {
    calls.add('$name|$grade|$email|$consent');
    if (error != null) throw error!;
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
}
