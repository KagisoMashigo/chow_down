import '../recipe/amounts.dart';
import '../recipe/recipe.dart';
import 'page_reader.dart';

final _ingredients = RegExp(
  r'^\W*(the\s+)?(ingredients?|what you.ll need|you.ll need|you will need|shopping list)\b[^a-z]*$',
  caseSensitive: false,
);
final _method = RegExp(
  r'^\W*(the\s+)?(method|instructions?|directions?|steps|preparation|how to( make( it| this)?)?)\b[^a-z]*$',
  caseSensitive: false,
);
final _notes = RegExp(
  r'^\W*((cook.s |recipe |chef.s |top |handy |helpful )?(notes?|tips?|hints)|variations?|storage|to store)\b[^a-z]*$',
  caseSensitive: false,
);

/// Printed under many recipes, and not part of cooking them.
final _numbers = RegExp(
  r'^\W*(nutrition(al)?( \w+){0,3}|per serving|(amount|nutrients) per serving)\b[^a-z]*$',
  caseSensitive: false,
);

bool isIngredientsHeading(String line) => _ingredients.hasMatch(line);
bool isMethodHeading(String line) => _method.hasMatch(line);
bool isHeading(String line) =>
    [_ingredients, _method, _notes, _numbers].any((h) => h.hasMatch(line));

final _nutrition = RegExp(
  r'^\W*(nutrition(al)? (information|facts|analysis|values?)\b.*\d|'
  r'(trans fat|saturated fat|total fat|cholesterol|calories|carbohydrates?|dietary fib\w+|'
  r'sodium|protein|energy|kcal)\b.*\d|of an adult.s reference|typical values|\d{1,3}%$|g,)',
  caseSensitive: false,
);

final _credit = RegExp(r'^\W*recipe (courtesy|adapted|reproduced|from|by)\b', caseSensitive: false);

/// Several facts on one line: "Serves 4 | Prep time: 10 minutes".
final _factBreak = RegExp(
  r'\s*[|•·,]?\s+(?=(?:prep|preparation|cook|cooking|total|ready in|serves|servings?|makes|yields?)(?: time)?\s*:?\s*\d)|\s*\|\s*',
  caseSensitive: false,
);
final _fact = RegExp(
  r'^\W*(?:serves|servings?|makes|yields?|prep|preparation|cook|cooking|total)\b.*\d',
  caseSensitive: false,
);

bool isFact(String line) => line.length < 50 && _fact.hasMatch(line);

final _ignored = RegExp(r'^\s*(#\w+\s*)+$|^[\W_]*$');

/// Makes a recipe of pasted text: a message from mum, a caption, an old note. Uses its
/// headings if it has any, and otherwise what each line looks like. Without a [title], it's the
/// first line.
FoundRecipe? readText(String text, {String? title}) {
  final lines = [
    for (final l in text.split(RegExp(r'\r?\n')))
      if (!_ignored.hasMatch(l) && !_nutrition.hasMatch(l))
        if (l.length < 120 && _fact.hasMatch(l)) ...l.trim().split(_factBreak) else l.trim(),
  ];
  if (lines.length < 2) return null;

  final hasHeadings = lines.any(_ingredients.hasMatch) || lines.any(_method.hasMatch);
  int? servings, minutes, total;
  final about = <String>[];
  final ingredients = <String>[], method = <String>[], notes = <String>[], numbers = <String>[];
  var part = about;

  for (final (at, line) in lines.indexed) {
    if (_ingredients.hasMatch(line)) {
      part = ingredients;
      continue;
    }
    if (_method.hasMatch(line)) {
      part = method;
      continue;
    }
    if (hasHeadings && (ingredients.isNotEmpty || method.isNotEmpty)) {
      if (_notes.hasMatch(line)) {
        part = notes;
        continue;
      }
      if (_numbers.hasMatch(line)) {
        part = numbers;
        continue;
      }
    }
    if (identical(part, notes) || identical(part, numbers)) {
      part.add(line);
      continue;
    }
    if (_credit.hasMatch(line)) {
      notes.add(line);
      continue;
    }
    // "1 Heat the oil", "2 Add the onions", with no heading over them.
    if (identical(part, ingredients) && _isFirstStep(lines, at)) part = method;
    final serves = RegExp(
      r'^\W*(?:(?:gf|df|lf|nf|v|vg|ve)\W+)*(?:serves|servings?|makes|yields?)\b\D{0,12}(\d+)(?:\s*(?:servings|portions|people)\b.*|\D*(?:\d+\D*)?)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (serves != null && line.length < 60) {
      servings = int.parse(serves[1]!);
      continue;
    }
    final takes = RegExp(
      r'^\W*(?:(?:total|cook|cooking|prep|preparation)\s*)?(?:time\b|(?<=\w\s*):|(?<=\w\s+)(?=\d))\W*(.*)$',
      caseSensitive: false,
    ).firstMatch(line);
    // "Cook 10 minutes" among the steps is one of them.
    final step = identical(part, method) && !line.toLowerCase().contains('time');
    if (takes != null && line.length < 40 && !step) {
      final m = isoMinutes(takes[1]);
      if (m != null) {
        line.toLowerCase().contains('total') ? total = m : minutes = (minutes ?? 0) + m;
        continue;
      }
    }
    final bare = line.replaceFirst(RegExp(r'^[-•*▢☐✅➡️🔸\s]+', unicode: true), '');
    if (title == null && identical(part, about)) {
      title = bare.replaceFirst(RegExp(r'^title\s*:\s*', caseSensitive: false), '');
      continue;
    }
    if (hasHeadings) {
      // "For the sauce:" stays as it is, and becomes a heading.
      if (identical(part, method)) {
        // "Step 1" alone on its line, with the step on the next.
        if (_stepNumber.hasMatch(line)) continue;
        part.add(_step(bare, next: method.where((s) => !s.endsWith(':')).length + 1));
      } else {
        part.add(
          identical(part, ingredients) && _forThe.hasMatch(bare) && !bare.endsWith(':')
              ? '$bare:'
              : bare,
        );
      }
    } else if (_looksLikeIngredient(line, bare)) {
      ingredients.add(bare);
    } else if (ingredients.isEmpty && method.isEmpty && bare.length < 200) {
      about.add(bare);
    } else {
      method.add(_step(bare));
    }
  }
  // A heading over the method and none over the ingredients: they're what's above it.
  if (ingredients.isEmpty && method.isNotEmpty) {
    final first = about.indexWhere((l) => _looksLikeIngredient(l, l));
    if (first >= 0) {
      ingredients.addAll(about.skip(first));
      about.removeRange(first, about.length);
    }
  }
  if (ingredients.isEmpty && method.isEmpty) return null;
  title ??= 'Untitled recipe';
  return FoundRecipe(
    title: title.length > 90 ? '${title.substring(0, 87).trim()}…' : title,
    description: about.join(' '),
    notes: notes.join('\n'),
    servings: servings,
    totalMinutes: total ?? minutes,
    ingredients: sectionsFromText(_withAmounts(ingredients).join('\n')),
    method: sectionsFromText(method.join('\n')),
  );
}

bool _isFirstStep(List<String> lines, int at) {
  bool step(int n, String line) =>
      line.length > 30 && RegExp('^$n[.)]?\\s+\\p{Lu}\\p{Ll}+ ', unicode: true).hasMatch(line);
  return step(1, lines[at]) && lines.skip(at + 1).take(4).any((l) => step(2, l));
}

/// Puts "225g" and "butter" back on one line, where a table has been pulled apart.
List<String> _withAmounts(List<String> lines) {
  final result = <String>[];
  var waiting = false;
  for (final line in lines) {
    if (waiting && !line.endsWith(':') && ParsedLine(line).amount == null) {
      result.add('${result.removeLast()} $line');
    } else {
      result.add(line);
    }
    final amount = ParsedLine(line);
    waiting = amount.amount != null && amount.rest.trim().isEmpty;
  }
  return result;
}

final _stepNumber = RegExp(r'^\W*(step\s*)?\d{1,2}\W*$', caseSensitive: false);
final _forThe = RegExp(r'^for the \D{2,30}$', caseSensitive: false);

/// Without its number. "3 Fry the onions" only has one if it's the [next] step.
String _step(String line, {int? next}) => line
    .replaceFirst(RegExp(r'^(?:step\s*)?\d{1,2}\s*[.):]\s*', caseSensitive: false), '')
    .replaceFirst(RegExp('^$next\\s+(?=\\p{Lu})', unicode: true), '')
    .trim();

bool _looksLikeIngredient(String line, String bare) {
  // "1. Boil the pasta" starts with a number too, but it's a step.
  if (RegExp(r'^\s*(?:step\s*)?\d{1,2}\s*[.)]\s', caseSensitive: false).hasMatch(line)) {
    return false;
  }
  if (bare.length > 90) return false;
  if (ParsedLine(bare).amount != null) return true;
  return RegExp(r'^\s*[-•*▢☐]').hasMatch(line) && bare.length < 50 ||
      RegExp(
        r'\bto taste\b|^(a |an )?(pinch|handful|splash|drizzle|knob) of\b',
        caseSensitive: false,
      ).hasMatch(bare);
}
