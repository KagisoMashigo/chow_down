// Two phones, one account, against a Firebase that only exists on this Mac. Needs Java 21.
//
//   firebase emulators:exec --project demo-chow-down \
//     "flutter test integration_test/sync_test.dart -d <simulator>"
import 'dart:io';

import 'package:chow_down/data/cookbook.dart';
import 'package:chow_down/recipe/recipe.dart';
import 'package:chow_down/sync/account.dart';
import 'package:chow_down/sync/cloud_sync.dart';
import 'package:chow_down/sync/firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

class _Phone {
  _Phone() {
    book = Cookbook.open(home);
    sync = CloudSync(book, home, () => FirebaseFirestore.instance);
  }

  final home = Directory.systemTemp.createTempSync('sync');
  late final Cookbook book;
  late final CloudSync sync;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a whole life of an account', (tester) async {
    await tester.runAsync(() async {
      // Points at the pretend Firebase before anything is sent, so the real one isn't touched.
      final host = Platform.isAndroid ? '10.0.2.2' : 'localhost';
      final pretend = firebaseOptions.copyWith(projectId: 'demo-chow-down');
      await Firebase.initializeApp(options: pretend);
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(host, 8787);
      await FirebaseAuth.instance.signOut();

      final one = _Phone(), two = _Phone();
      final account = Account(one.sync);
      await account.start(options: pretend);
      final now = DateTime.now();
      await one.book.save(
        Recipe(
          id: newId(),
          title: 'Stew',
          ingredients: const [
            Section(['1 onion']),
          ],
          method: const [
            Section(['Wait 2 hours.']),
          ],
          addedAt: now,
          updatedAt: now,
        ),
      );

      final email = 'cook${now.millisecondsSinceEpoch}@example.com';
      await account.create(email, 'a-password');
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await one.sync.signedIn(uid);
      expect(one.sync.state, SyncState.upToDate);
      await two.sync.signedIn(uid);
      expect(two.book.recipes.single.title, 'Stew');
      expect(two.book.recipes.single.steps, ['Wait 2 hours.']);

      await two.book.save(two.book.recipes.single.copyWith(title: 'Better stew'));
      await two.sync.sync();
      await one.sync.sync();
      expect(one.book.recipes.single.title, 'Better stew');

      // Somebody else's recipes are out of reach.
      await expectLater(
        FirebaseFirestore.instance
            .collection('users/someone-else/saved_recipes')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>().having((e) => e.code, 'code', 'permission-denied')),
      );

      // The wrong password deletes nothing, the right one deletes the cloud's copy only.
      await expectLater(account.delete(password: 'wrong'), throwsA(isA<AccountException>()));
      final cloud = FirebaseFirestore.instance.collection('users/$uid/saved_recipes');
      expect((await cloud.get(const GetOptions(source: Source.server))).docs, hasLength(1));
      expect(await account.delete(password: 'a-password'), isTrue);
      expect(FirebaseAuth.instance.currentUser, isNull);
      expect(one.book.recipes.single.title, 'Better stew');
    });
  });
}
