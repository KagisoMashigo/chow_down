import 'dart:io';

import 'package:chow_down/data/cookbook.dart';
import 'package:chow_down/data/shopping_list.dart';
import 'package:chow_down/data/timers.dart';
import 'package:chow_down/recipe/recipe.dart';
import 'package:chow_down/sync/cloud_format.dart';
import 'package:chow_down/sync/cloud_sync.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Directory _home() {
  final dir = Directory.systemTemp.createTempSync('chow');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

final _client = MockClient(
  (r) async => http.Response.bytes([1, 2, 3], 200, headers: {'content-type': 'image/jpeg'}),
);

Recipe _recipe(String id, {String? image}) => Recipe(
  id: id,
  title: 'Recipe $id',
  imageUrl: image,
  servings: 4,
  ingredients: const [
    Section(['1 egg', 'salt'], title: 'Base'),
  ],
  method: const [
    Section(['Boil for 5 minutes.']),
  ],
  tags: const ['dinner'],
  notes: 'Mine',
  favourite: true,
  cooked: [DateTime.utc(2026, 3, 1)],
  addedAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

class _Phone {
  _Phone(this.db, {Directory? home}) : home = home ?? _home() {
    book = Cookbook.open(this.home, client: _client);
    sync = CloudSync(book, this.home, () => db);
  }

  final FakeFirebaseFirestore db;
  final Directory home;
  late final Cookbook book;
  late final CloudSync sync;
}

class _Silent implements Alarm {
  final set_ = <int, DateTime>{};
  @override
  Future<bool> set(int id, DateTime at, String title, String body) async {
    set_[id] = at;
    return true;
  }

  @override
  Future<void> cancel(int id) async => set_.remove(id);
  @override
  Future<void> askToRingOnTime() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('recipes and their photos are still there after a restart', () async {
    final home = _home();
    final book = Cookbook.open(home, client: _client);
    await book.save(_recipe('a', image: 'https://x.example/a.jpg'));
    await book.keepPhoto('a');
    final again = Cookbook.open(home, client: _client).byId('a')!;
    expect(again.toJson(), book.byId('a')!.toJson());
    expect(Cookbook.open(home).photoOf(again)!.readAsBytesSync(), [1, 2, 3]);
  });

  test('one damaged file leaves the rest, and is kept', () async {
    final home = _home();
    await Cookbook.open(home, client: _client).save(_recipe('a'));
    File('${home.path}/recipes/b.json').writeAsStringSync('{"id": "b", ');
    expect(Cookbook.open(home).recipes.single.id, 'a');
    expect(File('${home.path}/recipes/b.json.unreadable').existsSync(), isTrue);
  });

  test('finds a recipe already saved from the same page', () async {
    final book = Cookbook.open(_home(), client: _client);
    final r = _recipe('a').toJson()..['sourceUrl'] = 'https://www.x.example/pie/';
    await book.save(Recipe.fromJson(r));
    expect(book.bySource('https://x.example/pie?utm=1')?.id, 'a');
    expect(book.bySource('https://x.example/cake'), isNull);
  });

  test('an export brings everything back', () async {
    final book = Cookbook.open(_home(), client: _client);
    await book.save(_recipe('a'));
    final other = Cookbook.open(_home(), client: _client);
    expect(await other.import(book.export()), 1);
    expect(other.byId('a')!.notes, 'Mine');
    expect(await other.import(book.export()), 0);
    expect(() => other.import({'app': 'other'}), throwsFormatException);
  });

  group('sync', () {
    test('carries recipes, edits and deletions between two phones', () async {
      final db = FakeFirebaseFirestore();
      final one = _Phone(db), two = _Phone(db);
      await one.book.save(_recipe('a'));
      await one.book.save(_recipe('b'));
      await one.sync.signedIn('me');
      await two.sync.signedIn('me');
      expect({for (final r in two.book.recipes) r.id}, {'a', 'b'});
      expect(two.book.byId('a')!.cooked, hasLength(1));

      await two.book.save(two.book.byId('a')!.copyWith(title: 'Better'));
      await two.book.remove('b');
      await two.sync.sync();
      await one.sync.sync();
      expect(one.book.recipes.single.title, 'Better');
      expect((await db.collection('users/me/saved_recipes').get()).docs, hasLength(1));
      expect(one.sync.state, SyncState.upToDate);
    });

    test('an edit here wins over a deletion elsewhere', () async {
      final db = FakeFirebaseFirestore();
      final one = _Phone(db), two = _Phone(db);
      await one.book.save(_recipe('a'));
      await one.sync.signedIn('me');
      await two.sync.signedIn('me');
      await two.book.remove('a');
      await two.sync.sync();
      await one.book.save(one.book.byId('a')!.copyWith(notes: 'New'));
      await one.sync.sync();
      await two.sync.sync();
      expect(two.book.byId('a')!.notes, 'New');
    });

    test('a deletion made offline is remembered after a restart', () async {
      final db = FakeFirebaseFirestore();
      final one = _Phone(db);
      await one.book.save(_recipe('a'));
      await one.sync.signedIn('me');
      one.sync.signedOut();
      await one.book.remove('a');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final again = _Phone(db, home: one.home);
      await again.sync.signedIn('me');
      expect(again.book.isEmpty, isTrue);
      expect((await db.collection('users/me/saved_recipes').get()).docs, isEmpty);
    });

    test('changing account never removes anything from this phone', () async {
      final db = FakeFirebaseFirestore();
      final one = _Phone(db);
      await one.book.save(_recipe('a'));
      await one.sync.signedIn('me');
      one.sync.signedOut();
      await one.sync.signedIn('someone');
      expect(one.book.recipes.single.id, 'a');
    });

    test('deleting the account clears the cloud, and only for this person', () async {
      final db = FakeFirebaseFirestore();
      final one = _Phone(db);
      await one.book.save(_recipe('a'));
      await one.sync.signedIn('me');
      await db.doc('users/me/edited_recipes/123').set({'title': 'from version 1'});
      await db.doc('users/someone/saved_recipes/9').set({'title': 'theirs'});
      await one.sync.deleteCloudCopy();
      expect((await db.collection('users/me/saved_recipes').get()).docs, isEmpty);
      expect((await db.collection('users/me/edited_recipes').get()).docs, isEmpty);
      expect((await db.collection('users/someone/saved_recipes').get()).docs, hasLength(1));
      expect(one.book.recipes.single.id, 'a');
    });

    test('brings back a recipe saved with version 1, and keeps it readable there', () async {
      final db = FakeFirebaseFirestore();
      final doc = db.doc('users/me/saved_recipes/Epic_Wings');
      await doc.set({
        'id': -1,
        'title': 'Epic Wings',
        'image': 'http://x.example/w.jpg',
        'readyInMinutes': 60,
        'servings': 6,
        'sourceUrl': 'https://x.example/wings//',
        'vegan': false,
        'summary': 'A <b>great</b> one',
        'cuisines': ['American'],
        'diets': [],
        'dishTypes': null,
        'extendedIngredients': [
          {'id': 1, 'name': 'paprika', 'original': '1/2 Tbsp paprika', 'amount': .5},
        ],
        'analyzedInstructions': [
          {
            'name': '',
            'steps': [
              {'number': 1, 'step': 'Bake for 45 minutes.', 'equipment': []},
            ],
          },
        ],
      });
      final one = _Phone(db);
      await one.sync.signedIn('me');
      final r = one.book.recipes.single;
      expect(
        (r.title, r.servings, r.minutes, r.sourceUrl),
        ('Epic Wings', 6, 60, 'https://x.example/wings/'),
      );
      expect(
        (r.ingredientLines.single, r.steps.single),
        ('1/2 Tbsp paprika', 'Bake for 45 minutes.'),
      );
      expect(
        (await doc.get()).data()!.containsKey('v2'),
        isFalse,
        reason: 'only reading changes nothing',
      );

      await one.book.save(r.copyWith(title: 'Epic Wings!'));
      await one.sync.sync();
      final after = (await doc.get()).data()!;
      expect((after['id'], after['title'], after['vegan']), (-1, 'Epic Wings!', false));
      expect(fromCloud('Epic_Wings', after)!.id, r.id);
      expect((await db.collection('users/me/saved_recipes').get()).docs, hasLength(1));
    });
  });

  test('shopping is counted by thing, and kept', () async {
    final home = _home();
    final list = ShoppingList.open(home)
      ..add(['2 onions'], recipe: 'Soup')
      ..add(['1 onion', 'milk']);
    expect(list.left, 2);
    list.tick(list.lines.take(2), true);
    expect(list.left, 1);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect([for (final l in ShoppingList.open(home).lines) l.done], [true, true, false]);
  });

  test('timers pause, resume, ring and survive a restart', () async {
    var now = DateTime(2026, 1, 1, 18);
    final home = _home(), alarm = _Silent();
    final timers = Timers.open(home, alarm, now: () => now);
    await timers.start('Simmer', const Duration(minutes: 10));
    final id = timers.all.single.id;
    now = now.add(const Duration(minutes: 4));
    await timers.pause(id);
    expect(alarm.set_, isEmpty);
    now = now.add(const Duration(hours: 1));
    expect(timers.all.single.remaining(now), const Duration(minutes: 6));
    await timers.resume(id);
    expect(alarm.set_[id], now.add(const Duration(minutes: 6)));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    now = now.add(const Duration(minutes: 7));
    final again = Timers.open(home, alarm, now: () => now);
    expect(again.all.single.rang(now), isTrue);
    await again.addMinute(id);
    expect(again.all.single.remaining(now), const Duration(minutes: 1));
    timers.dispose();
    again.dispose();
    expect(clock(const Duration(seconds: 245)), '4:05');
    expect(clock(const Duration(minutes: 80)), '1:20:00');
  });
}
