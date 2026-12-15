# Chow Down

Keep the recipes you love in one place, and cook from them without the life story, the pop-ups or
the phone going dark with flour on your hands.

My first app, started in September 2021 and rebuilt for 2.0.

## What it does

- **Add a recipe** by pasting a link, sharing a page to the app (Android), choosing or sharing a PDF,
  Word, text or web page file, pasting the text of a recipe from a message or a caption, or writing
  it yourself. The phone reads the page itself: no
  recipe API, no key, nothing to pay for.
- **Cook from it.** Scale it up or down, show it in metric or US cups, tick off ingredients, then go
  step by step in big type with the screen kept on. Any time in a step ("simmer for 20 minutes")
  is a tap away from a timer, and the timer rings even when the app is closed.
- **Shop for it.** Add a recipe's ingredients to one list that adds up the same things and sorts
  them by aisle. Share the list as text.
- **Discover** something new from [TheMealDB](https://www.themealdb.com), or get a dish picked for
  you from your own cookbook tonight.
- **Keep it.** Everything lives on the phone and works offline. Sign in (email or Google) to back
  up and sync between phones, or save a copy of all your recipes as a file. Recipes saved with
  version 1 come back when you sign in with the same account.

## Then and now

| 2023 | 2026 |
| --- | --- |
| <img src="assets/screenshots/Screenshot_20230111-124824.png" width="260"> | <img src="assets/screenshots/2.0/cookbook.png" width="260"> |
| <img src="assets/screenshots/Screenshot_20230111-130401.png" width="260"> | <img src="assets/screenshots/2.0/recipe.png" width="260"> |
| <img src="assets/screenshots/Screenshot_20230111-130602.png" width="260"> | <img src="assets/screenshots/2.0/cook.png" width="260"> |

<img src="assets/screenshots/2.0/add.png" width="200"> <img src="assets/screenshots/2.0/scaled.png" width="200"> <img src="assets/screenshots/2.0/shopping.png" width="200"> <img src="assets/screenshots/2.0/discover.png" width="200"> <img src="assets/screenshots/2.0/dark.png" width="200">

## How it reads a recipe

Most recipe sites describe their recipe for search engines in a standard format
([schema.org/Recipe](https://schema.org/Recipe)). `lib/import/page_reader.dart` reads that first,
then the older microdata form, and then falls back to looking for "Ingredients" and "Method"
headings. Pasted text goes through `lib/import/text_reader.dart`.

Documents go through `lib/import/document_reader.dart`, on the phone. A PDF only says where each
letter is printed, so `lib/import/page_layout.dart` works out the columns, wrapped lines and headings
before the text is read like any other. A book's recipes are listed to choose from, and a dish's
photo comes along if the file has one. Scans, which are pictures with no text, can't be read.

The app asks for the page as itself (`ChowDown/2.0`). Some sites turn that away. Rather than
pretend to be a browser, it opens the page in a browser inside the app, where you can see it,
accept the site's terms or sign in, and then tap **Save recipe**.

To try it on some links or files from the command line:

```sh
dart run tools/try_import.dart https://www.bbcgoodfood.com/recipes/... recipe.pdf
```

## Running it

Needs Flutter 3.50 or later. iOS builds use Swift Package Manager, so there's no CocoaPods step.

```sh
flutter pub get
flutter run
```

If the first iOS build stops at fetching packages, Xcode is waiting on the keychain to download the
PDF reader. This gets it once, without asking the keychain:

```sh
cd ios && xcodebuild -workspace Runner.xcworkspace -scheme Runner \
  -clonedSourcePackagesDirPath ../build/ios/SourcePackages \
  -packageAuthorizationProvider netrc -resolvePackageDependencies
```

Tests:

```sh
flutter test                                              # everything that needs no phone
flutter test integration_test/phone_test.dart -d <phone>  # the browser, timers, Firebase answering
flutter drive --driver test_driver/tour.dart --target integration_test/tour_test.dart -d <phone>
```

The tour goes through the whole app with real recipe sites and saves a screenshot of each screen
in `build/tour`. Add `--dart-define DARK=true` for dark mode. It keeps its recipes in a folder of
its own, so it never touches yours.

`integration_test/sync_test.dart` signs up, syncs between two pretend phones and deletes the
account, all against Firebase's local emulators (needs Java 21):

```sh
firebase emulators:exec --only auth,firestore --project demo-chow-down \
  "flutter test integration_test/sync_test.dart -d <simulator>"
```

## Before a release

- **Android signing.** Release builds use `android/key.properties` if it's there (`storeFile`,
  `storePassword`, `keyAlias`, `keyPassword`), and the debug key if it isn't.
- **Google sign-in on Android** only works for a signing key whose SHA-1 is added to the Android
  app in the Firebase console (Project settings).
- **TheMealDB** is free with the test key `1` for development and personal use. An app in a store
  should use [its own key](https://www.themealdb.com/api.php), in `lib/import/meal_db.dart`.
- The icons and launch screens are drawn by `tools/make_icons.py`.
- **Licences.** The privacy policy links to `LICENCES.txt`. After changing packages, build the APK and
  run `tools/make_licences.py` to update the file.

## Layout

```
lib/
  recipe/    what a recipe is; amounts, scaling, units; words; the shopping list's maths
  import/    reading recipe pages, documents and pasted text; TheMealDB
  data/      the files on the phone: cookbook, shopping list, timers, settings, alarms
  sync/      the optional account and Firestore sync
  ui/        colours, type, the logo, shared pieces
  screens/   one file per screen
```

Firestore rules live in `firestore.rules`: each account can read and write only its own recipes.

## Credits

Fonts: [Outfit](https://fonts.google.com/specimen/Outfit) and
[Lato](https://fonts.google.com/specimen/Lato), both under the SIL Open Font License. Dishes in
Discover come from [TheMealDB](https://www.themealdb.com).

[Privacy policy](PRIVACY_POLICY.md)
