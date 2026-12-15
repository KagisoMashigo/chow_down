import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/cookbook.dart';
import 'data/preferences.dart';
import 'data/shopping_list.dart';
import 'data/timers.dart';
import 'import/meal_db.dart';
import 'screens/shell.dart';
import 'sync/account.dart';
import 'sync/cloud_sync.dart';
import 'ui/look.dart';
import 'ui/native.dart';

/// Everything the app keeps, opened from one folder.
class Kitchen {
  Kitchen(Directory home, Alarm alarm, {http.Client? client})
    : cookbook = Cookbook.open(home, client: client),
      shopping = ShoppingList.open(home),
      preferences = Preferences.open(home),
      timers = Timers.open(home, alarm),
      mealDb = MealDb(client: client) {
    sync = CloudSync(cookbook, home, () => FirebaseFirestore.instance);
    account = Account(sync);
  }

  final Cookbook cookbook;
  final ShoppingList shopping;
  final Preferences preferences;
  final Timers timers;
  final MealDb mealDb;
  late final CloudSync sync;
  late final Account account;
}

class ChowDown extends StatelessWidget {
  const ChowDown(this.kitchen, {super.key, this.tab = 0});

  final Kitchen kitchen;
  final int tab;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: kitchen.cookbook),
      ChangeNotifierProvider.value(value: kitchen.shopping),
      ChangeNotifierProvider.value(value: kitchen.preferences),
      ChangeNotifierProvider.value(value: kitchen.timers),
      ChangeNotifierProvider.value(value: kitchen.sync),
      ChangeNotifierProvider.value(value: kitchen.account),
      Provider.value(value: kitchen.mealDb),
    ],
    builder: (context, _) => MaterialApp(
      title: 'Chow Down',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const NativeScrolling(),
      theme: look(Brightness.light),
      darkTheme: look(Brightness.dark),
      themeMode: context.select<Preferences, ThemeMode>((p) => p.theme),
      home: Shell(tab: tab),
    ),
  );
}
