/// How a recipe looks in Firestore.
///
/// Version 1 of the app wrote Spoonacular's format to `users/{uid}/saved_recipes`. Version 2
/// uses the same place, so old recipes are found and the security rules stay as they were.
/// It writes the old fields too, so a phone with version 1 can still open everything, and
/// keeps its own copy under `v2`.
library;

import 'package:uuid/uuid.dart';

import '../import/page_reader.dart';
import '../recipe/recipe.dart';

Map<String, dynamic> toCloud(Recipe r, {required int number}) {
  var step = 0, ingredient = 0;
  return {
    'id': number,
    'title': r.title,
    'image': r.imageUrl,
    'readyInMinutes': r.minutes,
    'servings': r.servings,
    'sourceUrl': r.sourceUrl,
    'sourceName': r.sourceName,
    'extendedIngredients': [
      for (final line in r.ingredientLines) {'id': ++ingredient, 'name': line, 'original': line},
    ],
    'analyzedInstructions': [
      for (final s in r.method)
        {
          'name': s.title ?? '',
          'steps': [
            for (final line in s.lines)
              {'number': ++step, 'step': line, 'ingredients': [], 'equipment': []},
          ],
        },
    ],
    'v2': r.copyWith(photo: () => null).toJson(),
  };
}

/// The number version 1 knows a recipe by. At least six digits, or it would delete the
/// wrong document.
int numberFor(String id) {
  var hash = 7;
  for (final c in id.codeUnits) {
    hash = (hash * 31 + c) & 0x3fffffff;
  }
  return 100000 + hash;
}

/// Null if the document isn't a recipe either version could have written.
Recipe? fromCloud(String docId, Map<String, dynamic> data) {
  try {
    if (data['v2'] case final Map v2) {
      final recipe = Recipe.fromJson(Map<String, dynamic>.from(v2));
      // It becomes a file name, so it must look like one of ours.
      return RegExp(r'^[\w-]{1,64}$').hasMatch(recipe.id) ? recipe : null;
    }
    return _fromVersion1(docId, data);
  } catch (_) {
    return null;
  }
}

Recipe? _fromVersion1(String docId, Map<String, dynamic> data) {
  String? text(String key) {
    final v = data[key];
    final t = v is String ? cleanText(v) : '';
    return t.isEmpty ? null : t;
  }

  int? positive(String key) {
    final v = data[key];
    return v is num && v > 0 ? v.round() : null;
  }

  final title = text('title');
  if (title == null) return null;
  final ingredients = [
    for (final e in data['extendedIngredients'] as List? ?? const [])
      if (e is Map)
        if (cleanText('${e['original'] ?? e['originalString'] ?? e['name'] ?? ''}') case final t
            when t.isNotEmpty)
          t,
  ];
  var method = [
    for (final s in data['analyzedInstructions'] as List? ?? const [])
      if (s is Map)
        Section([
          for (final step in s['steps'] as List? ?? const [])
            if (step is Map) cleanText('${step['step'] ?? ''}'),
        ], title: cleanText('${s['name'] ?? ''}').isEmpty ? null : cleanText('${s['name']}')),
  ].where((s) => s.lines.isNotEmpty).toList();
  if (method.isEmpty && data['instructions'] is String) {
    final steps = splitSteps(data['instructions'] as String);
    if (steps.isNotEmpty) method = [Section(steps)];
  }
  // Version 1 added a slash to every link, which breaks some of them.
  final source = text('sourceUrl')?.replaceFirst(RegExp(r'/{2,}$'), '/');
  // It kept no dates, so these sort after anything new and lose to any edit.
  final when = DateTime.utc(2024);
  return Recipe(
    id: const Uuid().v5(Namespace.url.value, 'chow_down:$docId'),
    title: title,
    imageUrl: text('image')?.replaceFirst(RegExp('^http:'), 'https:'),
    sourceName: text('sourceName') ?? text('creditsText'),
    sourceUrl: source,
    totalMinutes: positive('readyInMinutes'),
    servings: positive('servings'),
    ingredients: ingredients.isEmpty ? const [] : [Section(ingredients)],
    method: method,
    tags: {
      for (final key in ['dishTypes', 'cuisines', 'diets'])
        for (final t in (data[key] as List? ?? const []).take(2)) '$t'.toLowerCase(),
    }.take(5).toList(),
    addedAt: when,
    updatedAt: when,
  );
}
