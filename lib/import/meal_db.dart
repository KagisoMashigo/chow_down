import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../recipe/recipe.dart';
import 'page_reader.dart';

/// A dish in brief, as a list shows it.
class Dish {
  const Dish(this.id, this.title, this.imageUrl, {this.found});

  final String id, title, imageUrl;

  /// The whole recipe, when it came along with the search.
  final FoundRecipe? found;
}

/// TheMealDB: a free, community-made collection of recipes, for when you need ideas.
///
/// "1" is its public key for development and personal use. A shop release needs a key of
/// its own, from https://www.themealdb.com/api.php.
class MealDb {
  MealDb({http.Client? client}) : _client = client ?? http.Client();

  static const _key = '1';
  final http.Client _client;
  final _cache = <String, List<Map<String, dynamic>>>{};

  Future<List<Map<String, dynamic>>> _get(String call, {bool fresh = false}) async {
    if (!fresh && _cache[call] != null) return _cache[call]!;
    final response = await _client
        .get(Uri.parse('https://www.themealdb.com/api/json/v1/$_key/$call'))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw http.ClientException('TheMealDB: ${response.statusCode}');
    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final list = json.values.firstOrNull;
    final result = [
      // Nothing found is null, or sometimes a sentence.
      if (list is List)
        for (final m in list) Map<String, dynamic>.from(m as Map),
    ];
    if (!fresh) _cache[call] = result;
    return result;
  }

  Future<List<Dish>> search(String words) async => [
    for (final m in await _get('search.php?s=${Uri.encodeQueryComponent(words)}')) ?_dish(m),
  ];

  Future<List<Dish>> byKind(String kind) async => [
    for (final m in await _get('filter.php?c=${Uri.encodeQueryComponent(kind)}')) ?_dish(m),
  ];

  Future<List<Dish>> byPlace(String place) async => [
    for (final m in await _get('filter.php?a=${Uri.encodeQueryComponent(place)}')) ?_dish(m),
  ];

  Future<Dish?> random() async => (await _get('random.php', fresh: true)).map(_dish).firstOrNull;

  Future<FoundRecipe?> recipe(Dish dish) async =>
      dish.found ?? (await _get('lookup.php?i=${dish.id}')).map(readMeal).firstOrNull;

  Dish? _dish(Map<String, dynamic> m) {
    final id = m['idMeal'], title = m['strMeal'], image = m['strMealThumb'];
    if (id is! String || title is! String || image is! String) return null;
    return Dish(id, title, image, found: m['strInstructions'] == null ? null : readMeal(m));
  }
}

const kinds = [
  'Chicken', 'Beef', 'Pasta', 'Seafood', 'Vegetarian', 'Vegan', 'Dessert', 'Breakfast',
  'Lamb', 'Pork', 'Side', 'Starter', //
];
const places = [
  'Italian', 'Indian', 'Thai', 'Mexican', 'Japanese', 'Moroccan', 'Greek', 'Jamaican',
  'Vietnamese', 'French', 'Chinese', 'British', 'American', 'Turkish', 'Spanish', //
];

FoundRecipe readMeal(Map<String, dynamic> m) {
  String field(String name) => (m[name] as String? ?? '').trim();
  final ingredients = [
    for (var i = 1; i <= 20; i++)
      if (field('strIngredient$i') case final what when what.isNotEmpty)
        '${field('strMeasure$i')} $what'.trim(),
  ];
  final source = field('strSource');
  return FoundRecipe(
    title: field('strMeal'),
    sourceName: 'TheMealDB',
    sourceUrl: source.startsWith('http')
        ? source
        : 'https://www.themealdb.com/meal/${field('idMeal')}',
    imageUrl: field('strMealThumb').isEmpty ? null : field('strMealThumb'),
    ingredients: ingredients.isEmpty ? const [] : [Section(ingredients)],
    method: [Section(splitSteps(field('strInstructions')))],
    tags: [
      for (final t in ['strCategory', 'strArea'])
        if (field(t).isNotEmpty) field(t).toLowerCase(),
    ],
  );
}

T pick<T>(List<T> from) => from[Random().nextInt(from.length)];
