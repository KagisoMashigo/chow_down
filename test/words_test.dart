import 'package:chow_down/recipe/shopping.dart';
import 'package:chow_down/recipe/words.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('knows what to buy', () {
    const names = {
      '2 large garlic cloves, crushed': 'garlic cloves',
      '3 cloves garlic, minced': 'garlic',
      '1 (400g) tin of chopped tomatoes': 'tinned chopped tomatoes',
      '2 x 400g tins chickpeas': 'tinned chickpeas',
      '500g / 1lb beef mince': 'beef mince',
      '1 tbsp olive oil, plus extra for frying': 'olive oil',
      'freshly ground black pepper': 'ground black pepper',
      'Salt to taste': 'Salt',
      '2 Tbsp avocado or coconut oil': 'avocado or coconut oil',
      '100g parmigiano reggiano (, finely shredded (Note 2))': 'parmigiano reggiano',
      '175g guanciale (or pancetta (Note 1) or bacon), cut in batons': 'guanciale',
      '200g flour (sifted': 'flour',
      '2 eggs)': 'eggs',
    };
    names.forEach((line, want) => expect(ingredientName(line), want, reason: line));
  });

  test('water from the tap isn’t shopping', () {
    for (final line in ['1 cup water', '½ cup pasta cooking water', '200ml boiling water', 'Ice']) {
      expect(isFromTheTap(ingredientName(line)), isTrue, reason: line);
    }
    for (final line in ['1 cup coconut water', '1 tsp rose water', '500ml sparkling water']) {
      expect(isFromTheTap(ingredientName(line)), isFalse, reason: line);
    }
  });

  test('finds the ingredients a step uses', () {
    const list = [
      '2 tbsp olive oil', '1 tsp sesame oil', '600g chicken thighs', '2 garlic cloves',
      '1 onion, diced', '400ml chicken stock', '2 tomatoes', //
    ];
    List<String> used(String step) => [
      for (final i in ingredientsInStep(step, list)) ingredientName(list[i]),
    ];
    expect(used('Heat the olive oil and fry the onions.'), ['olive oil', 'onion']);
    expect(used('Brown the chicken, then add the garlic.'), ['chicken thighs', 'garlic cloves']);
    expect(used('Pour in the stock with the tomatoes.'), ['chicken stock', 'tomatoes']);
    expect(used('Rest for five minutes.'), isEmpty);
    const either = ['2 tbsp butter or olive oil', '1 medium white or yellow onion, diced'];
    expect(ingredientsInStep('Add oil and onion.', either), [0, 1]);
    expect(ingredientsInStep('Melt the butter.', either), [0]);
  });

  test('finds the times in a step', () {
    List<int> minutes(String step) => [for (final t in timesInStep(step)) t.duration.inMinutes];
    expect(minutes('Simmer for 20 minutes.'), [20]);
    expect(minutes('Bake 15-20 mins, then rest for five minutes'), [15, 5]);
    expect(minutes('Cook for 1 hour 30 minutes'), [90]);
    expect(minutes('Cook for 1½ hours'), [90]);
    expect(minutes('Leave for half an hour'), [30]);
    expect(minutes('Chill for an hour and a half'), [90]);
    expect(minutes('A 10-minute rest'), [10]);
    expect(minutes('Add 2 tbsp oil and 3 handfuls of rice'), isEmpty);
    expect(timesInStep('Blitz for 30 seconds').single.duration.inSeconds, 30);
    const step = 'Simmer for 20 minutes, stirring.';
    final t = timesInStep(step).single;
    expect(step.substring(t.start, t.end), '20 minutes');
  });

  test('puts things in the right part of the shop', () {
    const aisles = {
      'tomato paste': Aisle.cupboard,
      'tinned plum tomatoes': Aisle.cupboard,
      'tomatoes': Aisle.produce,
      'beef mince': Aisle.meat,
      'milk': Aisle.dairy, 'coconut milk': Aisle.cupboard, 'ground cumin': Aisle.spices,
      'chicken stock': Aisle.cupboard, 'eggplant': Aisle.produce, 'eggs': Aisle.dairy,
      'plain flour': Aisle.cupboard, 'frozen peas': Aisle.frozen, 'kitchen roll': Aisle.other,
      'avocado or coconut oil': Aisle.cupboard,
      'parmigiano reggiano': Aisle.dairy, 'guanciale': Aisle.meat,
      'graham crackers': Aisle.other, 'butternut squash': Aisle.produce, //
    };
    aisles.forEach((name, want) => expect(aisleFor(name), want, reason: name));
  });

  test('adds the same thing from different recipes together', () {
    final groups = groupShopping(const [
      ShoppingLine(id: '1', text: '1⅓ onions, diced', recipe: 'Curry'),
      ShoppingLine(id: '2', text: '1 large onion', recipe: 'Chilli'),
      ShoppingLine(id: '3', text: '500g beef mince', recipe: 'Chilli'),
      ShoppingLine(id: '4', text: '1 kg beef mince'),
      ShoppingLine(id: '5', text: 'kitchen roll'),
    ]);
    final onions = groups[Aisle.produce]!.single;
    expect((onions.name, onions.amount), ('onions', '3'));
    expect(onions.recipes, {'Curry', 'Chilli'});
    expect(groups[Aisle.meat]!.single.amount, '1500g');
    expect(groups[Aisle.other]!.single.amount, '');
  });
}
