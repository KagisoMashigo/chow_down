import 'dart:io';

import 'package:chow_down/app.dart';
import 'package:chow_down/data/timers.dart';
import 'package:chow_down/recipe/recipe.dart';
import 'package:chow_down/screens/add_page.dart';
import 'package:chow_down/screens/edit_page.dart';
import 'package:chow_down/screens/recipe_page.dart';
import 'package:chow_down/screens/sign_in_page.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoAlertDialog, CupertinoMenuItem;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class _Silent implements Alarm {
  @override
  Future<bool> set(int id, DateTime at, String title, String body) async => false;
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> askToRingOnTime() async {}
}

final _web = MockClient((r) async {
  if (r.url.path.contains('filter.php')) {
    return http.Response(
      '{"meals":[{"idMeal":"1","strMeal":"Pie","strMealThumb":"https://x.example/p.jpg"}]}',
      200,
    );
  }
  return http.Response('', 404);
});

Recipe _recipe(String id, String title, {int servings = 4}) => Recipe(
  id: id,
  title: title,
  description: 'A long and winding description of where this dish came from. ' * 4,
  author: 'Someone with quite a long name',
  sourceName: 'A Site With A Long Name',
  sourceUrl: 'https://x.example/$id',
  prepMinutes: 15,
  cookMinutes: 75,
  servings: servings,
  ingredients: const [
    Section(['2 tbsp olive oil', '1 onion, finely chopped and left to sit', '400g tin tomatoes']),
    Section(['1 egg', 'salt'], title: 'For the topping that goes on at the end'),
  ],
  method: const [
    Section(['Fry the onion in the olive oil for 10 minutes, then simmer for 1 hour 30 minutes.']),
    Section(['Add the egg. Bake at 350°F for 15 to 20 minutes.'], title: 'Topping'),
  ],
  tags: const ['dinner', 'slow'],
  addedAt: DateTime(2026, 1, int.parse(id)),
  updatedAt: DateTime(2026),
);

const _phones = TargetPlatformVariant({TargetPlatform.android, TargetPlatform.iOS});

void main() {
  late Directory home;
  late Kitchen kitchen;

  setUpAll(() async {
    // With the test font, every letter is a wide square, and nothing fits as it really does.
    for (final (family, file) in [('Outfit', 'Outfit'), ('Lato', 'Lato-Regular')]) {
      final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  setUp(() {
    home = Directory.systemTemp.createTempSync('screens');
    kitchen = Kitchen(home, _Silent(), client: _web);
    // Writing files doesn't finish inside a widget test's own clock.
    addTearDown(() => home.deleteSync(recursive: true));
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    bool full = true,
    int tab = 0,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    if (full) {
      await tester.runAsync(() async {
        await kitchen.cookbook.save(_recipe('1', 'Tomato bake with an egg on it'));
        await kitchen.cookbook.save(_recipe('2', 'Supercalifragilistic stew'));
        await kitchen.cookbook.save(_recipe('3', 'Pie'));
      });
    }
    await tester.pumpWidget(ChowDown(kitchen, tab: tab));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    // Lists only build what's near the screen.
    for (var i = 0; i < 12 && finder.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -150));
      await tester.pump();
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final (name, size, text) in [
    ('an ordinary phone', const Size(390, 844), 1.0),
    ('a small phone', const Size(320, 568), 1.0),
    ('a small phone with large text', const Size(320, 640), 2.0),
    ('a phone on its side', const Size(844, 390), 1.3),
    ('a tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('everything fits on $name', (tester) async {
      await start(tester, size: size, text: text);
      kitchen.shopping.add(['2 onions', '500g beef', '1 cup beef'], recipe: 'Pie');
      for (final tab in ['Discover', 'Shopping', 'You', 'Cookbook']) {
        await tap(tester, find.text(tab).last);
      }
      await tap(tester, find.text('Pie'));
      expect(find.text('Start cooking'), findsOneWidget);
      final page = find.byType(CustomScrollView).last;
      for (var i = 0; i < 8; i++) {
        await tester.drag(page, const Offset(0, -260));
        await tester.pump();
      }
      await tap(tester, find.text('Start cooking'));
      await tap(tester, find.text('Start'));
      await tap(tester, find.byIcon(Icons.timer_outlined));
      expect(kitchen.timers.all, hasLength(1));
      await tap(tester, find.text('Next'));
      await tap(tester, find.text('Finish'));
      expect(find.text('Recipe finished'), findsOneWidget);
      await kitchen.timers.stop(1);
      await tap(tester, find.byTooltip('Stop cooking'));
      await tap(tester, find.byTooltip('More'));
      await tap(tester, find.text('Edit'));
      expect(find.byType(EditPage), findsOneWidget);
      await tap(tester, find.byTooltip('Close'));
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      for (final p in const [AddPage(), SignInPage()]) {
        navigator.push(MaterialPageRoute<void>(builder: (_) => p));
        await tester.pumpAndSettle();
        navigator.pop();
        await tester.pumpAndSettle();
      }
    }, variant: _phones);
  }

  testWidgets('the welcome fits with large text', (tester) async {
    await start(tester, size: const Size(320, 568), text: 2, full: false);
    expect(find.text('Add your first recipe'), findsOneWidget);
  });

  testWidgets('a pasted recipe can be kept, and scaled', (tester) async {
    await start(tester, full: false);
    await tap(tester, find.text('Add your first recipe'));
    await tester.enterText(
      find.byType(TextField),
      'Gran’s stew\nServes 2\nIngredients\n1 onion\n300g beef\nMethod\n1. Fry.\n2. Wait 2 hours.',
    );
    await tester.pump();
    await tap(tester, find.text('Find recipe'));
    await tester.pumpAndSettle();
    expect(find.text('Gran’s stew'), findsOneWidget);
    await tap(tester, find.byTooltip('Increase amount'));
    await tap(tester, find.byTooltip('Increase amount'));
    expect(find.text('Serves 4'), findsOneWidget);
    expect(find.textContaining('600g beef', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Save recipe'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(kitchen.cookbook.recipes.single.title, 'Gran’s stew');
    expect(find.text('Start cooking'), findsOneWidget);
  });

  testWidgets('a recipe’s ingredients go on the shopping list without scrolling', (tester) async {
    await start(tester);
    await tester.tap(find.text('Supercalifragilistic stew').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to shopping list'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('5 items added to shopping list'), findsOneWidget);
    expect(kitchen.shopping.lines.map((l) => l.recipe), everyElement('Supercalifragilistic stew'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(kitchen.shopping.lines, isEmpty);
    await tester.pumpAndSettle();
  });

  testWidgets('the whole shopping list is cleared, and put back', (tester) async {
    await start(tester);
    await tap(tester, find.text('Shopping').last);
    expect(find.byTooltip('Clear the list'), findsNothing);
    kitchen.shopping.add(['2 onions', '500g beef', 'milk']);
    kitchen.shopping.tick([kitchen.shopping.lines.first], true);
    await tester.pump();
    await tap(tester, find.byTooltip('Clear the list'));
    expect(kitchen.shopping.lines, isEmpty);
    expect(find.text('Shopping list is empty'), findsOneWidget);
    expect(find.byTooltip('Clear the list'), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect([for (final l in kitchen.shopping.lines) l.done], [true, false, false]);
    await tester.pumpAndSettle();
  }, variant: _phones);

  testWidgets('recipes are chosen from a book, and saved one by one', (tester) async {
    await start(tester, full: false);
    final copy = File('${home.path}/shared')
      ..writeAsBytesSync(File('test/documents/book.pdf').readAsBytesSync());
    openAdd(tester.element(find.text('Cookbook').last), file: (path: copy.path, name: 'Book.pdf'));
    await tester.pump();
    await tester.pump();
    expect(find.text('from Book.pdf'), findsOneWidget);
    for (var i = 0; i < 50 && find.text('2 recipes found').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(copy.existsSync(), isFalse);
    await tap(tester, find.text('Leek soup'));
    expect(find.text('Add photo'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Save recipe'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('2 recipes found'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(kitchen.cookbook.recipes.single.title, 'Leek soup');
  }, variant: _phones);

  testWidgets('a document’s photo is saved with its recipe', (tester) async {
    await start(tester);
    final photo = File('test/documents/dish.png').readAsBytesSync();
    final found = _recipe('9', 'Photographed stew');
    Navigator.of(tester.element(find.text('Cookbook').last), rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => RecipePage(found: found, photo: photo),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add photo'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text('Save recipe'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    final saved = kitchen.cookbook.byId('9')!;
    expect(kitchen.cookbook.photoOf(saved)!.readAsBytesSync(), photo);
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  testWidgets('a deleted recipe can be brought back', (tester) async {
    await start(tester);
    await tap(tester, find.text('Pie'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Delete'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(kitchen.cookbook.byId('3'), isNull);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(kitchen.cookbook.byId('3')!.title, 'Pie');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
  }, variant: _phones);

  testWidgets('leaving a half-written recipe asks first', (tester) async {
    await start(tester);
    await tap(tester, find.text('Pie'));
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Edit'));
    await tester.enterText(find.byType(TextField).first, 'Better pie');
    await tester.pump();
    await tap(tester, find.byTooltip('Close'));
    expect(find.text('Discard changes?'), findsOneWidget);
    await tap(tester, find.text('Keep editing'));
    await tester.tap(find.text('Save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    final saved = kitchen.cookbook.byId('3')!;
    expect(saved.title, 'Better pie');
    expect((saved.prepMinutes, saved.cookMinutes), (15, 75), reason: 'untouched times stay');
    expect(saved.ingredients.last.title, 'For the topping that goes on at the end');
  }, variant: _phones);

  testWidgets('menus and dialogs are the phone’s own', (tester) async {
    final apple = debugDefaultTargetPlatformOverride == TargetPlatform.iOS;
    await start(tester);
    await tap(tester, find.text('Pie'));
    await tap(tester, find.byTooltip('Units'));
    expect(find.byType(CupertinoMenuItem), apple ? findsNWidgets(3) : findsNothing);
    await tap(tester, find.text('Metric'));
    expect(kitchen.preferences.units.name, 'metric');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, find.text('Edit'));
    await tester.enterText(find.byType(TextField).first, 'Better pie');
    await tester.pump();
    await tap(tester, find.byTooltip('Close'));
    expect(find.byType(CupertinoAlertDialog), apple ? findsOneWidget : findsNothing);
    await tap(tester, find.text('Discard'));
    expect(find.byType(EditPage), findsNothing);
  }, variant: _phones);

  testWidgets('going to the top moves only the open tab', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 100);
    await start(tester, size: const Size(390, 500));
    ScrollPosition position(String title) =>
        Scrollable.of(tester.element(find.text(title, skipOffstage: false).first)).position;
    final cookbook = position('Search recipes or ingredients');
    cookbook.jumpTo(120);
    await tap(tester, find.text('You').last);
    final you = position('Units');
    you.jumpTo(80);
    await tester.pump();
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    expect((you.pixels, cookbook.pixels), (0, 120));
    you.jumpTo(80);
    // What iOS sends when the status bar is tapped.
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.statusBar.name,
      SystemChannels.statusBar.codec.encodeMethodCall(const MethodCall('handleScrollToTop')),
      null,
    );
    await tester.pumpAndSettle();
    expect((you.pixels, cookbook.pixels), (0, 120));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('search looks in the ingredients too', (tester) async {
    await start(tester);
    await tester.enterText(find.byType(TextField), 'tomato bake');
    await tester.pumpAndSettle();
    expect(find.text('Tomato bake with an egg on it'), findsOneWidget);
    expect(find.text('Supercalifragilistic stew'), findsNothing);
    await tester.enterText(find.byType(TextField), 'olive');
    await tester.pumpAndSettle();
    expect(find.text('Supercalifragilistic stew'), findsOneWidget);
  });

  testWidgets('a link shared from another app is fetched right away', (tester) async {
    await start(tester, full: false);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'chow_down/platform',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('shared', 'Try this https://nowhere.invalid/pie'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // Tests have no internet, so this is as far as it gets.
    expect(find.text('Can’t reach the site. Check your connection.'), findsOneWidget);
  });
}
