# Chow Down

Flutter recipe app. Local-first: one JSON file per recipe in the app's documents folder; signing in
is optional and syncs to Firestore. See README.md for what it does and how to run it.

- UI uses the `material_ui` package (not `package:flutter/material.dart`), provider and
  ChangeNotifier. iOS uses Swift Package Manager (no CocoaPods).
- `flutter analyze` must be clean and `flutter test` green. Format with `dart format`
  (page width 100, set in analysis_options.yaml).
- Recipe import must stay honest: identify as `ChowDown/2.0`, never spoof a browser or work around
  a site that refuses. A refused page is opened visibly in the in-app browser instead.
- Firestore: the app writes `users/{uid}/saved_recipes` with version 1's fields kept alongside a
  `v2` map, so phones still on version 1 can read it. Don't break that without a plan, and don't
  change the live rules or data in the `chow-down-d9b94` project without asking.
- With the Firebase CLI, always pass `--account` and `--project chow-down-d9b94` explicitly.
- Tests that need a device are in `integration_test/`. The tour (`tour_test.dart`) uses its own
  temporary folder; nothing should ever touch a real user's recipes.

## Words in the app

The owner's rule: plain words, the way people talk.

- Name the thing, never "it": "Edit", "Recipe saved", not "Change it", "It's in your cookbook".
- No jokes, asides or hedges, and no line that repeats the heading or what's already on screen.
- One word for each action: *Save* a recipe, never keep, grab or get.
- Sentence case. No full stop on a one-clause line; full stops between two.
- Errors say what happened, then what to do: "Can't reach the site. Check your connection."
- Kept on purpose, by the owner (15 Dec 2026): "Every recipe you love, ready to cook.", "Paste a link, or a
  whole recipe from a message or a caption.", "More garlic. Always more garlic." and "Surprise me".
- Propose new wording before changing what's there.
