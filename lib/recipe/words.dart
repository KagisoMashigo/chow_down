/// What an ingredient is called, which step uses it, and where it is in the shop.
library;

import 'amounts.dart';

const _prep = {
  'fresh', 'freshly', 'large', 'medium', 'small', 'big', 'finely', 'roughly', 'thinly',
  'thickly', 'coarsely', 'lightly', 'chopped', 'diced', 'sliced', 'minced', 'grated',
  'crushed', 'peeled', 'shredded', 'cubed', 'melted', 'softened', 'cooked', 'uncooked',
  'ripe', 'boneless', 'skinless', 'skin-on', 'bone-in', 'optional', 'heaped', 'level',
  'good', 'quality', 'free-range', 'organic', 'cold', 'warm', 'hot', 'boiling', 'lukewarm',
  'beaten', 'sifted', 'packed', 'cracked', 'toasted', 'rinsed', 'drained', 'trimmed',
  'halved', 'quartered', 'squeezed', 'extra', 'additional', 'plus', 'more', 'your',
  'favourite', 'favorite', 'tinned', 'canned', 'a', 'an', 'the', 'of', 'x', 'some', 'few', //
};
const _containers = {
  'can', 'cans', 'tin', 'tins', 'jar', 'jars', 'packet', 'packets', 'package', 'packages',
  'pack', 'packs', 'bag', 'bags', 'bunch', 'bunches', 'handful', 'handfuls', 'pinch',
  'pinches', 'dash', 'dashes', 'splash', 'drizzle', 'knob', 'stick', 'sticks', 'slice',
  'slices', 'sprig', 'sprigs', 'stalk', 'stalks', 'clove', 'cloves', 'head', 'heads',
  'piece', 'pieces', 'cube', 'cubes', 'sheet', 'sheets', 'rib', 'ribs', 'ear', 'ears',
  'bottle', 'bottles', 'carton', 'cartons', 'box', 'boxes', 'thumb', 'inch', 'cm', //
};

/// What to buy: "2 large garlic cloves, crushed" is "garlic cloves",
/// "1 (400g) tin of chopped tomatoes" is "tinned chopped tomatoes".
String ingredientName(String raw) {
  var rest = _withoutBrackets(ParsedLine(raw).rest)
      .replaceAll(RegExp(r'\*+'), '')
      .split(
        RegExp(
          r'[,;:]| - | – | for (?=serving|garnish|greasing|frying|dusting)| to (?=taste|serve|garnish)',
        ),
      )
      .first;
  // "x 400g tins": the size of a pack, once the number of packs is gone.
  rest = rest.replaceFirst(RegExp(r'^\s*x\s+', caseSensitive: false), '');
  final size = ParsedLine(rest);
  if (size.amount?.unit != null) rest = size.rest;

  final words = rest.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  var tinned = false;
  while (words.length > 1 &&
      (_prep.contains(words.first.toLowerCase()) ||
          _containers.contains(words.first.toLowerCase()))) {
    if (const {'tin', 'tins', 'can', 'cans'}.contains(words.removeAt(0).toLowerCase())) {
      // Tinned tomatoes are a different thing to buy from tomatoes, chopped or not.
      tinned = true;
      if (words.length > 1 && words.first.toLowerCase() == 'of') words.removeAt(0);
      break;
    }
  }
  if (tinned) words.insert(0, 'tinned');
  while (words.length > 1 && _prep.contains(words.last.toLowerCase())) {
    words.removeLast();
  }
  final name = words.join(' ').trim();
  return name.isEmpty ? raw.trim() : name;
}

/// Takes out "(or bacon (Note 1))" whole, from the inside out, and any bracket left without a pair.
String _withoutBrackets(String text) {
  final pair = RegExp(r'\([^()]*\)|\[[^\[\]]*\]');
  while (pair.hasMatch(text)) {
    text = text.replaceAll(pair, ' ');
  }
  return text.replaceFirst(RegExp(r'(?<=\S\s*)[(\[].*'), '').replaceAll(RegExp(r'[()\[\]]'), ' ');
}

final _tap = RegExp(
  r'^((pasta|cooking|reserved|starchy|tap|filtered|iced?|ice-cold|crushed|hot|cold|warm|boiling|lukewarm|tepid) )*'
  r'(water|ice|ice cubes)$',
  caseSensitive: false,
);

/// Water and ice, by their [name]: never worth a line on a shopping list. Coconut water is.
bool isFromTheTap(String name) => _tap.hasMatch(name);

final _or = RegExp(r'\s+(?:or|and/or)\s+', caseSensitive: false);

String stem(String word) {
  final w = word.toLowerCase().replaceAll(RegExp(r"[^a-zà-ÿ'-]"), '');
  if (w.length < 4) return w;
  if (w.endsWith('leaves')) return '${w.substring(0, w.length - 6)}leaf';
  if (w.endsWith('ies')) return '${w.substring(0, w.length - 3)}y';
  if (w.endsWith('oes')) return w.substring(0, w.length - 2);
  if (w.endsWith('ss') || w.endsWith('us') || w.endsWith('is')) return w;
  return w.endsWith('s') ? w.substring(0, w.length - 1) : w;
}

List<String> _stems(String text) => [
  for (final m in RegExp(r"[a-zA-Zà-ÿ][a-zA-Zà-ÿ'-]*").allMatches(text)) stem(m[0]!),
];

/// Words that name a part or a form: a step says "chicken" for "chicken thighs".
const _partWords = {
  'breast', 'thigh', 'fillet', 'leaf', 'clove', 'stalk', 'wing', 'drumstick', 'leg', 'steak',
  'mince', 'chunk', 'piece', 'cube', 'powder', 'seed', 'flake', 'floret', 'sprig', 'spear',
  'stick', 'kernel', 'half', 'root', 'bulb', 'shoulder', 'chop', 'rasher', 'noodle', 'bean', //
};

/// Positions in [ingredients] of the ones this step mentions.
List<int> ingredientsInStep(String step, List<String> ingredients) {
  final words = _stems(step);
  final text = ' ${words.join(' ')} ';
  final heads = <int, String>{};
  final exact = <String>{};
  for (var i = 0; i < ingredients.length; i++) {
    // "butter or olive oil" may be either in the step.
    for (final choice in ingredientName(ingredients[i]).split(_or)) {
      final name = _stems(choice).where((w) => w.length > 2 && !_prep.contains(w)).toList();
      if (name.isEmpty) continue;
      var head = name.last;
      if (name.length > 1 && _partWords.contains(head)) head = name[name.length - 2];
      if (!words.contains(head)) continue;
      heads[i] = head;
      if (name.length > 1 && text.contains(' ${name.join(' ')} ')) exact.add('$i');
    }
  }
  return [
    for (final e in heads.entries)
      // "sesame oil" in the step means that one, not the olive oil as well.
      if (exact.contains('${e.key}') ||
          !heads.entries.any((o) => o.value == e.value && exact.contains('${o.key}')))
        e.key,
  ];
}

/// A length of time a step mentions, and where it says so.
class StepTime {
  const StepTime(this.start, this.end, this.duration);

  final int start, end;
  final Duration duration;
}

const _numberWords = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8,
  'nine': 9, 'ten': 10, 'fifteen': 15, 'twenty': 20, 'thirty': 30, 'forty': 40, 'sixty': 60, //
};
final _n = '(?:\\d+(?:\\.\\d+)?\\s*[½¼¾]?|[½¼¾]|${_numberWords.keys.join('|')})';
final _timePattern = RegExp(
  '\\b(half an hour|an hour and a half|an hour)\\b|'
  '(?<![\\w/.])($_n)(?:\\s*(?:-|–|—|to|or)\\s*($_n))?(?:\\s+|-)?(hours?|hrs?|h|minutes?|mins?|seconds?|secs?)\\b'
  '(?:\\s*(?:and\\s*|,\\s*)?($_n)\\s*(minutes?|mins?)\\b)?',
  caseSensitive: false,
);

double _timeNumber(String text) {
  final t = text.trim().toLowerCase();
  final word = _numberWords[t];
  if (word != null) return word.toDouble();
  const parts = {'½': .5, '¼': .25, '¾': .75};
  var total = 0.0;
  for (final p in parts.entries) {
    if (t.contains(p.key)) total += p.value;
  }
  return total + (double.tryParse(t.replaceAll(RegExp(r'[^\d.]'), '')) ?? 0);
}

/// Every time a step mentions. For "15 to 20 minutes" it's the 15, so there's a chance
/// to look before it's too late.
List<StepTime> timesInStep(String step) => [
  for (final m in _timePattern.allMatches(step))
    if (_duration(m) case final d
        when d >= const Duration(seconds: 10) && d <= const Duration(hours: 24))
      StepTime(m.start, m.end, d),
];

Duration _duration(RegExpMatch m) {
  switch (m[1]?.toLowerCase()) {
    case 'half an hour':
      return const Duration(minutes: 30);
    case 'an hour':
      return const Duration(hours: 1);
    case 'an hour and a half':
      return const Duration(minutes: 90);
  }
  final each = switch (m[4]!.toLowerCase()[0]) {
    'h' => 3600,
    'm' => 60,
    _ => 1,
  };
  final more = m[5] == null || each != 3600 ? 0.0 : _timeNumber(m[5]!) * 60;
  return Duration(seconds: (_timeNumber(m[2]!) * each + more).round());
}

enum Aisle {
  produce('Fruit & veg'),
  meat('Meat & fish'),
  dairy('Dairy & eggs'),
  bakery('Bakery'),
  cupboard('Cupboard'),
  spices('Herbs & spices'),
  frozen('Frozen'),
  drinks('Drinks'),
  other('Everything else');

  const Aisle(this.label);
  final String label;
}

/// Checked in order, so "tomato paste" is a cupboard thing before "tomato" is a vegetable.
const _aisles = [
  (Aisle.frozen, ['frozen', 'ice cream', 'sorbet', 'puff pastry']),
  (
    Aisle.cupboard,
    [
      'stock', 'broth', 'paste', 'puree', 'purée', 'passata', 'sauce', 'ketchup', 'mustard',
      'mayonnaise', 'vinegar', 'coconut milk', 'coconut cream', 'peanut butter', 'condensed',
      'chopped tomatoes', 'tinned', 'canned', 'crushed tomatoes', 'plum tomatoes', 'sun-dried',
      'dried fruit', 'vanilla', 'black beans', 'kidney beans', 'baked beans', 'butter beans',
      'cannellini', 'ginger beer', 'golden syrup', 'maple syrup', 'evaporated', //
    ],
  ),
  (
    Aisle.spices,
    [
      'ground', 'dried', 'powder', 'flakes', 'cumin', 'paprika', 'turmeric', 'cinnamon',
      'nutmeg', 'cardamom', 'cayenne', 'garam masala', 'curry', 'oregano', 'bay lea', 'salt',
      'peppercorn', 'black pepper', 'white pepper', 'seasoning', 'star anise', 'saffron',
      'allspice', 'sumac', "za'atar", 'fennel seed', 'mustard seed', 'sesame seed', 'cloves', //
    ],
  ),
  (
    Aisle.meat,
    [
      'chicken', 'beef', 'pork', 'lamb', 'turkey', 'duck', 'bacon', 'ham', 'sausage', 'chorizo',
      'prosciutto',
      'pancetta',
      'guanciale',
      'mince',
      'steak',
      'salmon',
      'tuna',
      'cod',
      'prawn',
      'shrimp',
      'fish', 'mussel', 'squid', 'crab', 'anchov', 'haddock', 'veal', //
    ],
  ),
  (
    Aisle.produce,
    [
      'eggplant', 'butternut', 'onion', 'garlic', 'ginger', 'tomato', 'potato', 'carrot',
      'celery', 'pepper', 'chilli', 'chili', 'lemon', 'lime', 'orange', 'apple', 'banana',
      'berr', 'spinach', 'kale', 'lettuce', 'rocket', 'cabbage', 'broccoli', 'cauliflower',
      'courgette', 'zucchini', 'aubergine', 'mushroom', 'cucumber', 'avocado', 'leek', 'shallot',
      'scallion', 'basil', 'parsley', 'coriander', 'cilantro', 'mint', 'thyme', 'rosemary',
      'dill', 'chive', 'sage', 'squash', 'pumpkin', 'beetroot', 'asparagus', 'green bean',
      'mango', 'pineapple', 'peach', 'pear', 'cherr', 'grape', 'sprout', 'radish', 'fennel',
      'sweetcorn', 'lemongrass', 'pak choi', 'bok choy', 'peas', 'salad', 'herb', //
    ],
  ),
  (
    Aisle.dairy,
    [
      'milk',
      'butter',
      'cheese',
      'parmigiano',
      'pecorino',
      'cream',
      'yogurt',
      'yoghurt',
      'egg',
      'parmesan',
      'cheddar',
      'mozzarella', 'feta', 'ricotta', 'mascarpone', 'halloumi', 'crème', 'creme', 'ghee', //
    ],
  ),
  (
    Aisle.bakery,
    [
      'bread',
      'bun',
      'tortilla',
      'pitta',
      'pita',
      'naan',
      'bagel',
      'baguette',
      'brioche',
      'ciabatta',
    ],
  ),
  (
    Aisle.drinks,
    ['wine', 'beer', 'juice', 'cider', 'rum', 'vodka', 'brandy', 'coffee', 'tea', 'cola'],
  ),
  (
    Aisle.cupboard,
    [
      'flour', 'sugar', 'rice', 'pasta', 'spaghetti', 'noodle', 'oil', 'oats', 'honey', 'syrup',
      'lentil', 'chickpea', 'bean', 'quinoa', 'couscous', 'nut', 'almond', 'walnut', 'pecan',
      'cashew', 'raisin', 'chocolate', 'cocoa', 'baking', 'yeast', 'cornflour', 'cornstarch',
      'breadcrumb', 'panko', 'olive', 'caper', 'seed', 'lasagne', 'penne', 'macaroni', 'gelatin',
      'tahini', 'jam', 'soy', 'tofu', 'crouton', 'polenta', 'bulgur', //
    ],
  ),
];

Aisle aisleFor(String name) {
  // "avocado or coconut oil" is an oil: the last choice has the whole name.
  final lower = name.toLowerCase().split(_or).last;
  for (final (aisle, words) in _aisles) {
    // From the start of a word, so "ham" isn't found in "graham".
    if (words.any((w) => RegExp('(?:^|[^a-z])${RegExp.escape(w)}').hasMatch(lower))) return aisle;
  }
  return Aisle.other;
}
