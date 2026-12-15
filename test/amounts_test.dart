import 'package:chow_down/recipe/amounts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String x(String line, double by, [UnitSystem u = UnitSystem.asWritten]) =>
      ingredientText(line, scale: by, units: u);

  test('a line is left exactly as written when nothing changes', () {
    expect(x('1 1/2  cups Flour, sifted', 1), '1 1/2  cups Flour, sifted');
  });

  test('scales numbers of every kind', () {
    const doubled = {
      '1 cup milk': '2 cups milk',
      '1 1/2 cups flour': '3 cups flour',
      '1-1/2 cups flour': '3 cups flour',
      '½ tsp salt': '1 tsp salt',
      '1½ tbsp oil': '3 tbsp oil',
      '1 ¼ cups sugar': '2½ cups sugar',
      '0.5 teaspoon cumin': '1 teaspoon cumin',
      '500g beef mince': '1000g beef mince',
      '2 to 3 tablespoons water': '4–6 tablespoons water',
      '2-3 carrots': '4–6 carrots',
      '1,000 g potatoes': '2000 g potatoes',
      'about 2 cups stock': '4 cups stock',
      'salt to taste': 'salt to taste',
      'Juice of 1 lemon': 'Juice of 1 lemon',
      '1 cup plus 2 tbsp sugar': '2 cups plus 4 tbsp sugar',
    };
    doubled.forEach((line, want) => expect(x(line, 2), want, reason: line));
    expect(x('1 cup milk', .5), '½ cup milk');
    expect(x('2 cups milk', 1 / 3), '⅔ cup milk');
    expect(x('1 pound beef', 1.5), '1½ pounds beef');
  });

  test('counts agree with their nouns', () {
    expect(x('1 large egg', 2), '2 large eggs');
    expect(x('2 eggs', .5), '1 egg');
    expect(x('1 potato, peeled', 3), '3 potatoes, peeled');
  });

  test('a pack size is not an amount, but the same amount in other units is', () {
    expect(x('1 (400g) tin chopped tomatoes', 2), '2 (400g) tins chopped tomatoes');
    expect(x('2 x 400g tins beans', 2), '4 x 400g tins beans');
    expect(x('2 cans beans (400g each)', 2), '4 cans beans (400g each)');
    expect(x('500g / 1lb beef', 2), '1000g (2lb) beef');
    expect(x('1 cup (240ml) milk', 2), '2 cups (480ml) milk');
    expect(x('2 onions (about 300g)', 2), '4 onions (about 600g)');
  });

  test('converts to metric and back', () {
    const metric = {
      '1 cup flour': '125g flour',
      '1 cup milk': '240ml milk',
      '8 oz pasta': '225g pasta',
      '1 lb beef': '455g beef',
      '3 lbs beef': '1.4kg beef',
      '2 tbsp olive oil': '2 tbsp olive oil',
      '1 cup chopped onion': '1 cup chopped onion',
      '500g / 1lb beef': '500g beef',
      '2 eggs': '2 eggs',
      '1/2 cup peanut butter': '130g peanut butter',
    };
    metric.forEach((line, want) => expect(x(line, 1, UnitSystem.metric), want, reason: line));
    const us = {
      '250g plain flour': '2 cups plain flour',
      '500g beef mince': '1⅛ lb beef mince',
      '100g spinach': '3½ oz spinach',
      '240ml milk': '1 cup milk',
      '500g / 1lb beef': '1lb beef',
    };
    us.forEach((line, want) => expect(x(line, 1, UnitSystem.us), want, reason: line));
  });

  test('converts oven temperatures, unless both are given', () {
    expect(stepText('Heat to 350°F.', UnitSystem.metric), 'Heat to 175°C.');
    expect(stepText('Heat to 200C.', UnitSystem.us), 'Heat to 390°F.');
    expect(stepText('Heat to 350°F (180°C).', UnitSystem.metric), 'Heat to 350°F (180°C).');
    expect(stepText('Add 100 Chickpeas', UnitSystem.us), 'Add 100 Chickpeas');
  });
}
