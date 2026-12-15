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
final _ignored = RegExp(r'^\s*(#\w+\s*)+$|^[\W_]*$');

/// Makes a recipe of pasted text: a message from mum, a caption, an old note. Uses its
/// headings if it has any, and otherwise what each line looks like.
FoundRecipe? readText(String text) {
  final lines = [
    for (final l in text.split(RegExp(r'\r?\n')))
      if (!_ignored.hasMatch(l)) l.trim(),
  ];
  if (lines.length < 2) return null;

  final hasHeadings = lines.any(_ingredients.hasMatch) || lines.any(_method.hasMatch);
  String? title;
  int? servings, minutes;
  final about = <String>[];
  final ingredients = <String>[], method = <String>[];
  var part = about;

  for (final line in lines) {
    if (_ingredients.hasMatch(line)) {
      part = ingredients;
      continue;
    }
    if (_method.hasMatch(line)) {
      part = method;
      continue;
    }
    final serves = RegExp(
      r'^\W*(?:serves|servings?|makes|yield)\b\D{0,12}(\d+)\D*(?:\d+\D*)?$',
      caseSensitive: false,
    ).firstMatch(line);
    if (serves != null && line.length < 40) {
      servings = int.parse(serves[1]!);
      continue;
    }
    final takes = RegExp(
      r'^\W*(?:(?:total|cook|cooking|prep)\s*)?time\b\W*(.*)$',
      caseSensitive: false,
    ).firstMatch(line);
    if (takes != null && line.length < 40) {
      final m = isoMinutes(takes[1]);
      if (m != null) minutes = (minutes ?? 0) + m;
      continue;
    }
    final bare = line.replaceFirst(RegExp(r'^[-•*▢☐✅➡️🔸\s]+', unicode: true), '');
    if (title == null && identical(part, about)) {
      title = bare.replaceFirst(RegExp(r'^title\s*:\s*', caseSensitive: false), '');
      continue;
    }
    if (hasHeadings) {
      // "For the sauce:" stays as it is, and becomes a heading.
      part.add(identical(part, method) ? _step(bare) : bare);
    } else if (_looksLikeIngredient(line, bare)) {
      ingredients.add(bare);
    } else if (ingredients.isEmpty && method.isEmpty && bare.length < 200) {
      about.add(bare);
    } else {
      method.add(_step(bare));
    }
  }
  if (ingredients.isEmpty && method.isEmpty) return null;
  title ??= 'Untitled recipe';
  return FoundRecipe(
    title: title.length > 90 ? '${title.substring(0, 87).trim()}…' : title,
    description: about.join(' '),
    servings: servings,
    totalMinutes: minutes,
    ingredients: sectionsFromText(ingredients.join('\n')),
    method: sectionsFromText(method.join('\n')),
  );
}

String _step(String line) =>
    line.replaceFirst(RegExp(r'^(?:step\s*)?\d{1,2}\s*[.):]\s*', caseSensitive: false), '').trim();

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
