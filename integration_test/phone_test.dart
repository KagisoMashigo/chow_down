// What only a real phone can show: the browser, the timers' alarm, and that the Firebase
// project answers. It signs nobody in and creates nothing.
//
//   flutter test integration_test/phone_test.dart -d <phone>
import 'dart:convert';
import 'dart:io';

import 'package:chow_down/app.dart';
import 'package:chow_down/data/phone_alarm.dart';
import 'package:chow_down/data/timers.dart';
import 'package:chow_down/import/document_reader.dart';
import 'package:chow_down/import/page_reader.dart';
import 'package:chow_down/screens/browser_page.dart';
import 'package:chow_down/sync/account.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester tester, bool Function() done, {int seconds = 30}) async {
    for (var i = 0; i < seconds * 10 && !done(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('grabs a recipe from the page in the browser', (tester) async {
    FoundRecipe? found;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => found = await Navigator.push<FoundRecipe>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    BrowserPage(url: Uri.parse('https://www.loveandlemons.com/shakshuka-recipe/')),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await wait(tester, () => false, seconds: 2);
    await wait(tester, () => find.byType(LinearProgressIndicator).evaluate().isEmpty);
    await tester.tap(find.text('Save recipe'));
    await wait(tester, () => found != null);
    expect(found!.title, contains('Shakshuka'));
    expect(found!.ingredients.single.lines.length, greaterThan(8));
  });

  testWidgets('reads a PDF', (tester) async {
    const lines = ['Toast', 'Ingredients', '1 slice bread', 'Method', 'Toast the bread.'];
    final text = [
      for (final (i, l) in lines.indexed) 'BT /F 14 Tf 50 ${700 - 30 * i} Td ($l) Tj ET',
    ].join(' ');
    // The least a PDF can be. The reader finds its way without the usual index at the end.
    final pdf =
        '%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n'
        '2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n'
        '3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 600 800]/Contents 4 0 R/Resources'
        '<</Font<</F<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>>>>>>>endobj\n'
        '4 0 obj<</Length ${text.length}>>stream\n$text\nendstream endobj\n'
        'trailer<</Root 1 0 R>>\n%%EOF';
    final found = (await tester.runAsync(() => readDocument(utf8.encode(pdf))))!;
    expect(found.single.title, 'Toast');
    expect(found.single.ingredients.single.lines, ['1 slice bread']);
  });

  testWidgets('Firebase answers, and says no politely', (tester) async {
    final kitchen = Kitchen(Directory.systemTemp.createTempSync('phone'), PhoneAlarm());
    await tester.runAsync(kitchen.account.start);
    expect(kitchen.account.available, isTrue);
    String? message;
    await tester.runAsync(() async {
      try {
        await kitchen.account.signIn('nobody@example.com', 'not-a-password');
      } on AccountException catch (e) {
        message = e.message;
      }
    });
    expect(message, 'Wrong email or password');
  });

  testWidgets('a timer is handed to the phone, and taken back', (tester) async {
    final timers = Timers.open(Directory.systemTemp.createTempSync('phone'), PhoneAlarm());
    final plugin = FlutterLocalNotificationsPlugin();
    // An iPhone gives this kind of permission without asking. The app asks for the full one,
    // but nobody is here to answer.
    await plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true, provisional: true);
    // Not waited for: the phone may be asking a person for permission.
    timers.start('Simmer for 20 minutes', const Duration(minutes: 20)).ignore();
    var waiting = <PendingNotificationRequest>[];
    for (var i = 0; i < 100 && waiting.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      waiting = await plugin.pendingNotificationRequests();
    }
    expect(waiting.single.body, 'Simmer for 20 minutes');
    await timers.stop(timers.all.single.id);
    expect(await plugin.pendingNotificationRequests(), isEmpty);
    timers.dispose();
  });

  testWidgets('the screen can be kept on', (tester) async {
    await WakelockPlus.enable();
    expect(await WakelockPlus.enabled, isTrue);
    await WakelockPlus.disable();
  });
}
