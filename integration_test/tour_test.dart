// Goes through the app on a phone like a person would, with real recipes from the web, and
// takes a picture of every screen. It uses a folder of its own, never the phone's recipes.
//
//   TOUR=somewhere flutter drive --driver test_driver/tour.dart \
//     --target integration_test/tour_test.dart -d <phone> [--dart-define DARK=true]
import 'dart:io';

import 'package:chow_down/app.dart';
import 'package:chow_down/data/timers.dart';
import 'package:chow_down/screens/cook_page.dart';
import 'package:chow_down/ui/parts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

const _links = [
  'https://www.loveandlemons.com/shakshuka-recipe/',
  'https://www.recipetineats.com/butter-chicken/',
  'https://www.kingarthurbaking.com/recipes/banana-bread-recipe',
  'https://minimalistbaker.com/1-pot-red-lentil-chili/',
];

class _Silent implements Alarm {
  @override
  Future<bool> set(int id, DateTime at, String title, String body) async => true;
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<void> askToRingOnTime() async {}
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tour', (tester) async {
    final kitchen = Kitchen(Directory.systemTemp.createTempSync('tour'), _Silent());
    kitchen.preferences.theme = const bool.fromEnvironment('DARK')
        ? ThemeMode.dark
        : ThemeMode.light;

    Future<void> wait([int ms = 900]) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> waitFor(Finder finder, {int seconds = 40}) async {
      for (var i = 0; i < seconds * 10 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsWidgets);
    }

    var shots = 0;
    Future<void> shoot(String name) async {
      await wait();
      await binding.takeScreenshot('${'${++shots}'.padLeft(2, '0')}_$name');
    }

    Future<void> tap(Finder finder) async {
      expect(finder, findsWidgets);
      await tester.ensureVisible(finder.first);
      await tester.pump();
      await tester.tap(finder.first);
      await wait();
    }

    await tester.pumpWidget(ChowDown(kitchen));
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();
    await shoot('welcome');

    for (final (i, link) in _links.indexed) {
      await tap(
        i == 0 ? find.text('Add your first recipe') : find.bySemanticsLabel('Add a recipe'),
      );
      if (i == 0) await shoot('add');
      await tester.enterText(find.byType(TextField), link);
      await tester.pump();
      await tester.tap(find.text('Find recipe'));
      if (i == 0) {
        await tester.pump(const Duration(milliseconds: 280));
        await binding.takeScreenshot('00_fetching');
      }
      await waitFor(find.text('Save recipe'));
      await wait(1500);
      if (i == 0) await shoot('found');
      await tap(find.text('Save recipe'));
      await wait(1500);
      if (i < 3) await tap(find.byTooltip('Back'));
    }
    await wait(4000); // The message goes.

    await shoot('recipe');
    await tap(find.byTooltip('Add to favourites'));
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -620));
    await wait();
    await tap(find.byTooltip('Increase amount'));
    await tap(find.byTooltip('Increase amount'));
    await shoot('recipe_ingredients');
    await tester.scrollUntilVisible(
      find.textContaining('to shopping'),
      300,
      scrollable: find
          .descendant(of: find.byType(CustomScrollView).last, matching: find.byType(Scrollable))
          .first,
    );
    await tap(find.textContaining('to shopping'));
    await wait(3500);
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -900));
    await shoot('recipe_method');

    await tap(find.text('Start cooking'));
    await shoot('cook_list');
    await tap(find.text('Start'));
    await shoot('cook_step');
    // On to the first step with a time in it.
    while (find
        .descendant(of: find.byType(CookPage), matching: find.byIcon(Icons.timer_outlined))
        .evaluate()
        .isEmpty) {
      await tap(find.text('Next'));
    }
    await tester.tap(find.byIcon(Icons.timer_outlined).first);
    await wait(2500);
    await shoot('cook_timer');
    while (find.text('Finish').evaluate().isEmpty) {
      await tap(find.text('Next'));
    }
    await tap(find.text('Finish'));
    await wait(1500);
    await shoot('cook_done');
    await tester.enterText(find.byType(TextField), 'Better the next day.');
    await tap(find.text('Done'));
    await wait();
    expect(kitchen.cookbook.recipes.first.cooked, hasLength(1));
    expect(kitchen.cookbook.recipes.first.notes, 'Better the next day.');
    await tap(find.byTooltip('Back'));
    await shoot('cookbook');
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -420));
    await shoot('cookbook_scrolled');

    await tap(find.text('Shopping'));
    await shoot('shopping');
    await tap(find.byType(Tick).first);
    await shoot('shopping_ticked');

    await tap(find.text('Discover'));
    await waitFor(find.byType(DishCard));
    await wait(3000);
    await shoot('discover');
    await tap(find.text('Surprise me'));
    await waitFor(find.text('Save recipe'));
    await wait(2500);
    await shoot('surprise');
    await tap(find.byTooltip('Back'));

    await tap(find.text('You'));
    await shoot('you');
    for (final t in [...kitchen.timers.all]) {
      await kitchen.timers.stop(t.id);
    }
  });
}
