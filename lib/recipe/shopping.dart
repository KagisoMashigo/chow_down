import 'amounts.dart';
import 'words.dart';

/// One thing to buy, as a recipe or a person asked for it.
class ShoppingLine {
  const ShoppingLine({required this.id, required this.text, this.recipe, this.done = false});

  final String id;

  /// Already scaled: "400g beef mince".
  final String text;

  /// The recipe it's for, if any.
  final String? recipe;
  final bool done;

  ShoppingLine ticked(bool done) => ShoppingLine(id: id, text: text, recipe: recipe, done: done);

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'recipe': ?recipe, 'done': done};

  factory ShoppingLine.fromJson(Map<String, dynamic> json) => ShoppingLine(
    id: json['id'] as String,
    text: json['text'] as String,
    recipe: json['recipe'] as String?,
    done: json['done'] as bool? ?? false,
  );
}

/// Lines for the same thing, shown as one: the garlic for every recipe together.
class ShoppingGroup {
  ShoppingGroup(this.name, this.lines);

  final String name;
  final List<ShoppingLine> lines;

  Aisle get aisle => aisleFor(name);
  bool get done => lines.every((l) => l.done);
  Set<String> get recipes => {for (final l in lines) ?l.recipe};

  /// The total, or each amount where they don't add up: "500g + 2 cups".
  String get amount {
    final totals = <String, Amount>{};
    final order = <String>[];
    for (final line in lines) {
      final a = ParsedLine(line.text).amount;
      if (a == null) continue;
      final unit = a.unit;
      // Spoons stay spoons, weights add to weights, plain counts add to counts.
      final key = unit == null
          ? 'count'
          : unit.mass != null
          ? 'mass'
          : 'volume';
      final top = a.high ?? a.low;
      final sofar = totals[key];
      if (sofar == null) {
        order.add(key);
        totals[key] = Amount(top, unit: unit, unitText: a.unitText, gap: a.gap);
      } else {
        totals[key] = Amount(
          sofar.low + (unit == null ? top : top * unit.size / sofar.unit!.size),
          unit: sofar.unit,
          unitText: sofar.unitText,
          gap: sofar.gap,
        );
      }
    }
    return [
      for (final k in order)
        // Nobody sells a third of an onion.
        k == 'count' ? '${(totals[k]!.low - .01).ceil()}' : totals[k]!.format(),
    ].join(' + ');
  }
}

/// Puts the same things together, in the order of a walk round the shop.
Map<Aisle, List<ShoppingGroup>> groupShopping(List<ShoppingLine> lines) {
  final groups = <String, ShoppingGroup>{};
  for (final line in lines) {
    final name = ingredientName(line.text);
    final key = name.split(' ').map(stem).join(' ');
    (groups[key] ??= ShoppingGroup(name, [])).lines.add(line);
  }
  final result = <Aisle, List<ShoppingGroup>>{};
  for (final aisle in Aisle.values) {
    final here = groups.values.where((g) => g.aisle == aisle).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    if (here.isNotEmpty) result[aisle] = here;
  }
  return result;
}
