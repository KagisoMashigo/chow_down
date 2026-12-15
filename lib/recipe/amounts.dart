/// Reads the amounts in an ingredient line, so it can be scaled and converted.
library;

enum UnitSystem { asWritten, metric, us }

enum Unit {
  tsp(volume: 5, one: 'teaspoon', many: 'teaspoons', short: 'tsp'),
  tbsp(volume: 15, one: 'tablespoon', many: 'tablespoons', short: 'tbsp'),
  cup(volume: 240, one: 'cup', many: 'cups', short: 'cup'),
  floz(volume: 30, one: 'fluid ounce', many: 'fluid ounces', short: 'fl oz'),
  pint(volume: 473, one: 'pint', many: 'pints', short: 'pt'),
  quart(volume: 946, one: 'quart', many: 'quarts', short: 'qt'),
  ml(volume: 1, one: 'millilitre', many: 'millilitres', short: 'ml', metric: true),
  cl(volume: 10, one: 'centilitre', many: 'centilitres', short: 'cl', metric: true),
  dl(volume: 100, one: 'decilitre', many: 'decilitres', short: 'dl', metric: true),
  litre(volume: 1000, one: 'litre', many: 'litres', short: 'l', metric: true),
  gram(mass: 1, one: 'gram', many: 'grams', short: 'g', metric: true),
  kilo(mass: 1000, one: 'kilogram', many: 'kilograms', short: 'kg', metric: true),
  ounce(mass: 28.35, one: 'ounce', many: 'ounces', short: 'oz'),
  pound(mass: 453.6, one: 'pound', many: 'pounds', short: 'lb');

  const Unit({
    this.volume,
    this.mass,
    required this.one,
    required this.many,
    required this.short,
    this.metric = false,
  });

  /// Millilitres or grams in one of these.
  final double? volume;
  final double? mass;
  final String one, many, short;
  final bool metric;

  bool get isSpoon => this == tsp || this == tbsp;
  bool sameKind(Unit other) => (volume == null) == (other.volume == null);
  double get size => volume ?? mass!;
}

const _unitWords = {
  'teaspoon': Unit.tsp,
  'teaspoons': Unit.tsp,
  'tsp': Unit.tsp,
  'tsps': Unit.tsp,
  'tablespoon': Unit.tbsp,
  'tablespoons': Unit.tbsp,
  'tbsp': Unit.tbsp,
  'tbsps': Unit.tbsp,
  'tbs': Unit.tbsp,
  'tblsp': Unit.tbsp,
  'cup': Unit.cup,
  'cups': Unit.cup,
  'fl oz': Unit.floz,
  'fl. oz': Unit.floz,
  'fluid ounce': Unit.floz,
  'fluid ounces': Unit.floz,
  'pint': Unit.pint,
  'pints': Unit.pint,
  'pt': Unit.pint,
  'quart': Unit.quart,
  'quarts': Unit.quart,
  'qt': Unit.quart,
  'ml': Unit.ml,
  'millilitre': Unit.ml,
  'millilitres': Unit.ml,
  'milliliter': Unit.ml,
  'milliliters': Unit.ml,
  'cl': Unit.cl,
  'dl': Unit.dl,
  'l': Unit.litre,
  'litre': Unit.litre,
  'litres': Unit.litre,
  'liter': Unit.litre,
  'liters': Unit.litre,
  'g': Unit.gram,
  'gram': Unit.gram,
  'grams': Unit.gram,
  'gr': Unit.gram,
  'gm': Unit.gram,
  'gms': Unit.gram,
  'kg': Unit.kilo,
  'kilogram': Unit.kilo,
  'kilograms': Unit.kilo,
  'kilo': Unit.kilo,
  'kilos': Unit.kilo,
  'oz': Unit.ounce,
  'ounce': Unit.ounce,
  'ounces': Unit.ounce,
  'lb': Unit.pound,
  'lbs': Unit.pound,
  'pound': Unit.pound,
  'pounds': Unit.pound,
};

const _fractionValues = {
  '½': 1 / 2,
  '⅓': 1 / 3,
  '⅔': 2 / 3,
  '¼': 1 / 4,
  '¾': 3 / 4,
  '⅕': 1 / 5,
  '⅖': 2 / 5,
  '⅗': 3 / 5,
  '⅘': 4 / 5,
  '⅙': 1 / 6,
  '⅚': 5 / 6,
  '⅛': 1 / 8,
  '⅜': 3 / 8,
  '⅝': 5 / 8,
  '⅞': 7 / 8,
};

const _f = '[½⅓⅔¼¾⅕⅖⅗⅘⅙⅚⅛⅜⅝⅞]';
const _slash = '[/⁄]';
const _number =
    '(?:\\d+(?:\\s+|-|\\s+and\\s+)\\d+$_slash\\d+|\\d+$_slash\\d+|\\d+\\s*-?\\s*$_f|$_f|\\d+(?:[.,]\\d+)?)';
final String _unit =
    '(?:${(_unitWords.keys.toList()..sort((a, b) => b.length - a.length)).map(RegExp.escape).join('|')})';

/// One amount with its unit, if it has one: "1½ cups", "500g", "2 to 3".
final _amountPattern = RegExp(
  '($_number)(?:\\s*(?:-|–|—|\\bto\\b|\\bor\\b)\\s*($_number))?(?:(\\s*-?\\s*)($_unit)(?![a-zA-Z])\\.?)?',
  caseSensitive: false,
);

double _value(String text) {
  var s = text.trim().replaceAll('⁄', '/');
  var total = 0.0;
  for (final entry in _fractionValues.entries) {
    if (s.contains(entry.key)) {
      total += entry.value;
      s = s.replaceAll(entry.key, ' ');
    }
  }
  final fraction = RegExp(r'(\d+)/(\d+)').firstMatch(s);
  if (fraction != null) {
    final below = int.parse(fraction[2]!);
    if (below != 0) total += int.parse(fraction[1]!) / below;
    s = s.replaceRange(fraction.start, fraction.end, ' ');
  }
  final whole = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(s)?[0];
  if (whole != null) {
    // "1,000" is a thousand, "1,5" is one and a half.
    total += double.parse(
      RegExp(r',\d{3}$').hasMatch(whole) ? whole.replaceAll(',', '') : whole.replaceAll(',', '.'),
    );
  }
  return total;
}

class Amount {
  const Amount(this.low, {this.high, this.unit, this.unitText = '', this.gap = ' '});

  final double low;

  /// The top of a range: 3 in "2 to 3".
  final double? high;
  final Unit? unit;

  /// The unit as it was written, and the space before it.
  final String unitText, gap;

  Amount operator *(double by) => Amount(
    low * by,
    high: high == null ? null : high! * by,
    unit: unit,
    unitText: unitText,
    gap: gap,
  );

  static Amount _fromMatch(Match m) {
    final low = _value(m[1]!);
    final high = m[2] == null ? null : _value(m[2]!);
    // A descending "range" is a product code or a typo, so only keep the first.
    return Amount(
      low,
      high: high != null && high > low ? high : null,
      unit: _unitWords[m[4]?.toLowerCase()],
      unitText: m[4] ?? '',
      gap: m[3] ?? ' ',
    );
  }

  /// How it's written, keeping the writer's own style of unit.
  String format() {
    final metric = unit?.metric ?? false;
    final number = high == null
        ? formatNumber(low, metric: metric)
        : '${formatNumber(low, metric: metric)}–${formatNumber(high!, metric: metric)}';
    final u = unit;
    if (u == null) return number;
    final word = unitText.toLowerCase();
    final written = word == u.one || word == u.many
        ? ((high ?? low) > 1 ? u.many : u.one)
        : word == 'pound' || word == 'liter' || word == 'milliliter'
        ? ((high ?? low) > 1 ? '${unitText}s' : unitText)
        : unitText;
    return '$number${gap.isEmpty ? '' : ' '}$written';
  }
}

const _niceFractions = [
  (0.0, ''), (1 / 8, '⅛'), (1 / 4, '¼'), (1 / 3, '⅓'), (3 / 8, '⅜'), (1 / 2, '½'),
  (5 / 8, '⅝'), (2 / 3, '⅔'), (3 / 4, '¾'), (7 / 8, '⅞'), (1.0, ''), //
];

/// A number the way a cook would say it.
String formatNumber(double value, {bool metric = false}) {
  if (metric) {
    final step = value >= 1000
        ? 10
        : value >= 100
        ? 5
        : value >= 10
        ? 1
        : 0.1;
    final rounded = (value / step).round() * step;
    final text = rounded.toStringAsFixed(2);
    return text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  if (value >= 20) return value.round().toString();
  final whole = value.floor();
  final part = value - whole;
  final nearest = _niceFractions.reduce(
    (a, b) => (a.$1 - part).abs() <= (b.$1 - part).abs() ? a : b,
  );
  final base = nearest.$1 == 1.0 ? whole + 1 : whole;
  if (base == 0) return nearest.$2.isEmpty ? '⅛' : nearest.$2;
  return '$base${nearest.$2}';
}

/// What an ingredient line says, in parts: "2 cups", "plain flour, sifted".
class ParsedLine {
  final String raw;
  final Amount? amount;

  /// The same amount in other units: 1lb in "500g / 1lb beef".
  final List<Amount> others;

  /// Extra on top: 2 tbsp in "1 cup plus 2 tbsp".
  final Amount? plus;

  /// Everything after the amounts.
  final String rest;

  static final _lead = RegExp(
    r'^\s*(?:[-•*▢☐]\s*)?(?:(?:about|approx\.?|approximately|around|~)\s*)?',
    caseSensitive: false,
  );
  static final _other = RegExp(
    r'^\s*(?:/|\||\(\s*(?:about|approx\.?|approximately|around|~)?\s*(?=[\d½⅓⅔¼¾⅛⅜⅝⅞]))\s*',
    caseSensitive: false,
  );
  static final _plus = RegExp(r'^\s*(?:plus|\+|and)\s+', caseSensitive: false);

  factory ParsedLine(String raw) {
    final start = _lead.firstMatch(raw)!.end;
    final first = _amountPattern.matchAsPrefix(raw, start);
    if (first == null) return ParsedLine._plain(raw);
    final amount = Amount._fromMatch(first);
    if (amount.low == 0) return ParsedLine._plain(raw);
    var at = first.end;
    final others = <Amount>[];
    Amount? plus;

    // Only after a measure: in "1 (400g) tin" the 400g is the size of the tin.
    while (amount.unit != null) {
      final rest = raw.substring(at);
      final extra = plus == null && others.isEmpty ? _plus.firstMatch(rest) : null;
      if (extra != null) {
        final m = _amountPattern.matchAsPrefix(raw, at + extra.end);
        if (m == null || m[4] == null) break;
        plus = Amount._fromMatch(m);
        at = m.end;
        continue;
      }
      final other = _other.firstMatch(rest);
      if (other == null) break;
      final m = _amountPattern.matchAsPrefix(raw, at + other.end);
      if (m == null || m[4] == null) break;
      var end = m.end;
      if (other[0]!.contains('(')) {
        // "(480ml)" goes, "(480ml, at room temperature)" has more to say, so stays.
        final close = RegExp(r'^\s*\)').firstMatch(raw.substring(end));
        if (close == null) break;
        end += close.end;
      }
      others.add(Amount._fromMatch(m));
      at = end;
    }
    return ParsedLine._(
      raw,
      amount,
      others,
      plus,
      raw.substring(at).replaceFirst(RegExp(r'^\s*(?:of\s+)?'), '').trim(),
    );
  }

  const ParsedLine._plain(String raw) : this._(raw, null, const [], null, raw);
  const ParsedLine._(this.raw, this.amount, this.others, this.plus, this.rest);
}

/// The line for this many times the recipe, in the units asked for.
String ingredientText(String raw, {double scale = 1, UnitSystem units = UnitSystem.asWritten}) {
  if ((scale - 1).abs() < 0.001 && units == UnitSystem.asWritten) return raw;
  final line = ParsedLine(raw);
  final amount = line.amount;
  if (amount == null) return raw;

  final scaled = amount * scale;
  if (units == UnitSystem.asWritten) {
    final parts = [
      scaled.format(),
      if (line.plus != null) 'plus ${(line.plus! * scale).format()}',
      if (line.others.isNotEmpty) '(${line.others.map((o) => (o * scale).format()).join(' / ')})',
    ];
    return '${parts.join(' ')} ${_rest(line, scaled, scale)}'.trim();
  }

  final metric = units == UnitSystem.metric;
  bool fits(Amount a) => a.unit != null && (a.unit!.isSpoon || a.unit!.metric == metric);
  if (amount.unit == null || fits(amount)) {
    final plus = line.plus == null ? '' : ' plus ${(line.plus! * scale).format()}';
    return '${scaled.format()}$plus ${_rest(line, scaled, scale)}'.trim();
  }
  final written = line.others.where(fits).firstOrNull;
  if (written != null) {
    return '${(written * scale).format()} ${_rest(line, scaled, scale)}'.trim();
  }
  var total = scaled;
  final plus = line.plus;
  if (plus?.unit != null && plus!.unit!.sameKind(amount.unit!)) {
    total = Amount(
      scaled.low + plus.low * scale * plus.unit!.size / amount.unit!.size,
      unit: amount.unit,
      unitText: amount.unitText,
    );
  }
  final converted = _convert(total, line.rest, metric);
  return '${(converted ?? scaled).format()} ${_rest(line, scaled, scale)}'.trim();
}

/// The words after the amount, with any total in brackets scaled to match:
/// "onions (about 300g)" is a total, "tins (400g each)" is a size.
String _rest(ParsedLine line, Amount scaled, double scale) {
  var rest = line.rest;
  if ((scale - 1).abs() < 0.001) return rest;
  rest = rest.replaceAllMapped(
    RegExp(
      '\\((about|approx\\.?|approximately|around|~)\\s*($_number[^()]*)\\)',
      caseSensitive: false,
    ),
    (m) {
      final m2 = _amountPattern.matchAsPrefix(m[2]!);
      if (m2 == null || m2[4] == null || m2.end != m[2]!.trimRight().length) return m[0]!;
      return '(${m[1]} ${(Amount._fromMatch(m2) * scale).format()})';
    },
  );
  if (line.amount!.unit == null) {
    final many = (scaled.high ?? scaled.low) > 1;
    final wasMany = (line.amount!.high ?? line.amount!.low) > 1;
    if (many != wasMany) rest = _recount(rest, many: many);
  }
  return rest;
}

const _countNouns = {
  'egg': 'eggs',
  'yolk': 'yolks',
  'clove': 'cloves',
  'onion': 'onions',
  'shallot': 'shallots',
  'carrot': 'carrots',
  'potato': 'potatoes',
  'tomato': 'tomatoes',
  'lemon': 'lemons',
  'lime': 'limes',
  'orange': 'oranges',
  'apple': 'apples',
  'banana': 'bananas',
  'avocado': 'avocados',
  'pepper': 'peppers',
  'chilli': 'chillies',
  'cucumber': 'cucumbers',
  'can': 'cans',
  'tin': 'tins',
  'jar': 'jars',
  'packet': 'packets',
  'package': 'packages',
  'stick': 'sticks',
  'slice': 'slices',
  'sprig': 'sprigs',
  'stalk': 'stalks',
  'rib': 'ribs',
  'bunch': 'bunches',
  'handful': 'handfuls',
  'pinch': 'pinches',
  'leaf': 'leaves',
  'breast': 'breasts',
  'thigh': 'thighs',
  'fillet': 'fillets',
  'steak': 'steaks',
  'tortilla': 'tortillas',
  'bun': 'buns',
  'piece': 'pieces',
  'head': 'heads',
  'cube': 'cubes',
};
final _singular = {for (final e in _countNouns.entries) e.value: e.key};

/// "1 large egg" twice over is "2 large eggs". Only the first noun counts.
String _recount(String rest, {required bool many}) {
  final from = many ? _countNouns : _singular;
  // Brackets are blanked out rather than cut, so positions still match.
  final plain = rest.replaceAllMapped(RegExp(r'\([^)]*\)'), (m) => ' ' * m[0]!.length);
  for (final m in RegExp('[a-zA-Z]+').allMatches(plain.split(',').first)) {
    final to = from[m[0]!.toLowerCase()];
    if (to != null) return rest.replaceRange(m.start, m.end, to);
  }
  return rest;
}

/// Grams in 240 ml. Only everyday things that are sold by weight.
const _cupWeights = [
  ('almond flour', 96), ('bread flour', 130), ('flour', 125), ('icing sugar', 120),
  ('powdered sugar', 120), ("confectioners' sugar", 120), ('brown sugar', 213),
  ('sugar', 200), ('butter', 227), ('rice', 190), ('oats', 90), ('cocoa', 85),
  ('cornstarch', 120), ('cornflour', 120), ('honey', 340), ('syrup', 320),
  ('peanut butter', 258), ('chocolate chips', 170), ('parmesan', 90), ('cheddar', 113),
  ('mozzarella', 113), ('breadcrumbs', 108), ('panko', 60), ('walnuts', 113),
  ('almonds', 140), ('pecans', 110), ('raisins', 150), ('lentils', 190),
  ('quinoa', 170), ('yogurt', 245), ('yoghurt', 245), ('sour cream', 230), //
];
final _liquid = RegExp(
  r'\b(water|milk|buttermilk|cream|stock|broth|wine|beer|oil|juice|vinegar|sauce|passata|coffee|tea|cider|soda)\b',
  caseSensitive: false,
);

double? _cupWeight(String name) {
  final lower = name.toLowerCase();
  // "peanut butter" must win over "butter", so the longest name that fits.
  (String, int)? best;
  for (final w in _cupWeights) {
    if (RegExp('\\b${RegExp.escape(w.$1)}').hasMatch(lower) &&
        w.$1.length > (best?.$1.length ?? 0)) {
      best = w;
    }
  }
  return best?.$2.toDouble();
}

Amount? _convert(Amount a, String name, bool metric) {
  final unit = a.unit!;
  Amount to(double size, Unit u) => Amount(
    a.low * size / u.size,
    high: a.high == null ? null : a.high! * size / u.size,
    unit: u,
    unitText: u == Unit.cup && (a.high ?? a.low) * size / u.size > 1 ? 'cups' : u.short,
    gap: u.metric ? '' : ' ',
  );
  final weight = _cupWeight(name);
  if (metric) {
    if (unit.mass != null) {
      return to(unit.mass!, a.low * unit.mass! >= 1000 ? Unit.kilo : Unit.gram);
    }
    if (weight != null && !_liquid.hasMatch(name)) {
      return to(unit.volume! / 240 * weight, Unit.gram);
    }
    // A cup of chopped onion has no tidy weight. Cups are kinder than a guess.
    if (!_liquid.hasMatch(name)) return null;
    return to(unit.volume!, a.low * unit.volume! >= 1000 ? Unit.litre : Unit.ml);
  }
  if (unit.volume != null || weight != null) {
    final ml = unit.volume ?? unit.mass! / weight! * 240;
    final total = a.low * ml;
    return to(
      ml,
      total >= 59
          ? Unit.cup
          : total >= 14
          ? Unit.tbsp
          : Unit.tsp,
    );
  }
  return to(unit.mass!, a.low * unit.mass! >= 450 ? Unit.pound : Unit.ounce);
}

/// Oven temperatures in a step, in the units asked for.
String stepText(String step, UnitSystem units) {
  if (units == UnitSystem.asWritten) return step;
  final pattern = RegExp(
    r'(\d{2,3})\s*(?:°|º|˚|degrees?)?\s*([FC])\b(?!\w)|(\d{2,3})\s*degrees\s*(Fahrenheit|Celsius)',
  );
  final found = pattern.allMatches(step).toList();
  final scales = {for (final m in found) (m[2] ?? m[4]!)[0]};
  if (scales.length != 1) return step; // none, or both are already there
  final wanted = units == UnitSystem.metric ? 'C' : 'F';
  if (scales.single == wanted) return step;
  return step.replaceAllMapped(pattern, (m) {
    final t = int.parse(m[1] ?? m[3]!);
    final c = wanted == 'C' ? (t - 32) * 5 / 9 : t * 9 / 5 + 32;
    return '${(c / 5).round() * 5}°$wanted';
  });
}
