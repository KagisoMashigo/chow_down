import 'package:chow_down/import/fetcher.dart';
import 'package:chow_down/import/page_reader.dart';
import 'package:chow_down/import/text_reader.dart';
import 'package:chow_down/recipe/recipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _url = Uri.parse('https://food.example/stew');

FoundRecipe? _page(String body, {String head = ''}) =>
    readPage('<html><head>$head</head><body>$body</body></html>', _url);

FoundRecipe? _jsonLd(String json) =>
    _page('', head: '<script type="application/ld+json">$json</script>');

List<String> _lines(List<Section> sections) => [for (final s in sections) ...s.lines];

void main() {
  test('reads a full schema.org recipe inside a graph', () {
    final r = _jsonLd('''
      {"@context":"https://schema.org","@graph":[{"@type":"WebPage","name":"x"},{
        "@type":["Recipe","NewsArticle"],"name":"Bean &amp; Barley Stew","author":[{"@type":"Person","name":"Sam"}],
        "image":[{"url":"/s-150x150.jpg"},{"url":"/s-1200x900.jpg"}],
        "prepTime":"PT15M","cookTime":"PT1H","totalTime":"P0DT1H15M","recipeYield":["4","4 servings"],
        "recipeCategory":"Dinner, Soup","recipeCuisine":["Scottish"],"suitableForDiet":"https://schema.org/VeganDiet",
        "recipeIngredient":["1 cup barley (, rinsed)","2 tins beans ((Note 1))"],
        "recipeInstructions":[
          {"@type":"HowToSection","name":"Base","itemListElement":[{"@type":"HowToStep","text":"<p>Fry.</p>"}]},
          {"@type":"HowToStep","text":"Simmer for 1&nbsp;hour."}]}]}''')!;
    expect(r.title, 'Bean & Barley Stew');
    expect((r.author, r.sourceName, r.servings), ('Sam', 'food.example', 4));
    expect((r.prepMinutes, r.cookMinutes, r.totalMinutes), (15, 60, 75));
    expect(r.imageUrl, 'https://food.example/s-1200x900.jpg');
    expect(_lines(r.ingredients), ['1 cup barley (rinsed)', '2 tins beans (Note 1)']);
    expect(r.method.first.title, 'Base');
    expect(_lines(r.method), ['Fry.', 'Simmer for 1 hour.']);
    expect(r.tags, ['dinner', 'soup', 'scottish', 'vegan']);
  });

  test('copes with broken JSON and one long instruction', () {
    final r = _jsonLd('''
      [{"@type":"Recipe","name":"Toast","recipeIngredient":["2 slices bread",],
      "recipeInstructions":"1. Toast the
 bread. 2. Butter it. 3. Eat.",}]''')!;
    expect(_lines(r.method), ['Toast the bread.', 'Butter it.', 'Eat.']);
  });

  test('takes the fullest recipe when a page lists several', () {
    final r = _jsonLd(
      '''[{"@type":"Recipe","name":"Other"},
      {"@type":"Recipe","name":"This","recipeIngredient":["1 egg"],"recipeInstructions":"Boil."}]''',
    )!;
    expect(r.title, 'This');
  });

  test('keeps the ingredient headings of a recipe card', () {
    String group(String name, List<String> items) =>
        '<div class="wprm-recipe-ingredient-group"><h4 class="wprm-recipe-group-name">$name</h4>'
        '${items.map((i) => '<li class="wprm-recipe-ingredient">$i</li>').join()}</div>';
    final r = _page(
      group('Sauce:', ['1 tin tomatoes']) + group('Pasta', ['200g penne', 'salt']),
      head:
          '<script type="application/ld+json">{"@type":"Recipe","name":"Pasta",'
          '"recipeIngredient":["1 tin tomatoes","200g penne","salt"],"recipeInstructions":"Cook."}</script>',
    )!;
    expect(
      [for (final s in r.ingredients) (s.title, s.lines.length)],
      [('Sauce', 1), ('Pasta', 2)],
    );
  });

  test('reads microdata', () {
    final r = _page('''
      <div itemscope itemtype="http://schema.org/Recipe"><h1 itemprop="name">Soup</h1>
      <meta itemprop="totalTime" content="PT30M"><span itemprop="recipeYield">Serves 2</span>
      <li itemprop="recipeIngredient">1 leek</li>
      <div itemprop="recipeInstructions"><ol><li>Chop.</li><li>Boil.</li></ol></div></div>''')!;
    expect((r.title, r.totalMinutes, r.servings), ('Soup', 30, 2));
    expect(_lines(r.method), ['Chop.', 'Boil.']);
  });

  test('falls back to the headings on a plain page', () {
    final r = _page('''
      <h1>Gran's scones</h1><div class="w"><h2>Ingredients</h2><span>[edit]</span></div>
      <ul><li>225g flour</li></ul><h3>For the top</h3><ul><li>1 egg</li></ul>
      <h2>Method</h2><ol><li>Mix.</li><li>Bake for 12 minutes.</li></ol>
      <h2>Comments</h2><ul><li>Lovely!</li></ul>''')!;
    expect(r.title, "Gran's scones");
    expect([for (final s in r.ingredients) s.title], [null, 'For the top']);
    expect(_lines(r.method), ['Mix.', 'Bake for 12 minutes.']);
  });

  test('a page without a recipe is not made into one', () {
    expect(
      _page('<h1>News</h1><p>Nothing to eat.</p><h2>Ingredients</h2><ul><li>Luck</li></ul>'),
      isNull,
    );
  });

  test('reads pasted text with headings', () {
    final r = readText('''
Mum's curry 🍛
Serves 4
Total time: 45 minutes

Ingredients
- 2 onions
For the paste:
- 4 cloves garlic

Method
1. Fry the onions.
2) Add the rest.
#curry #dinner''')!;
    expect((r.title, r.servings, r.totalMinutes), ("Mum's curry 🍛", 4, 45));
    expect(
      [for (final s in r.ingredients) (s.title, s.lines.single)],
      [(null, '2 onions'), ('For the paste', '4 cloves garlic')],
    );
    expect(_lines(r.method), ['Fry the onions.', 'Add the rest.']);
  });

  test('reads pasted text without headings', () {
    final r = readText(
      'Eggs on toast\n2 eggs\n1 slice bread\nsalt to taste\n1. Boil the eggs\n2. Toast the bread',
    )!;
    expect(_lines(r.ingredients), ['2 eggs', '1 slice bread', 'salt to taste']);
    expect(_lines(r.method), ['Boil the eggs', 'Toast the bread']);
  });

  test('finds a link in what another app shares', () {
    expect(findLink('Look! https://a.example/pie?x=1.').toString(), 'https://a.example/pie?x=1');
    expect(findLink('http://a.example/pie').toString(), 'https://a.example/pie');
    expect(findLink('www.a.example/pie').toString(), 'https://www.a.example/pie');
    expect(findLink('2 eggs'), isNull);
  });

  test('says what went wrong', () async {
    Future<ImportProblem> problem(int status, [String body = '<p>Hi</p>']) async {
      try {
        await fetchRecipes(_url, client: MockClient((_) async => http.Response(body, status)));
      } on ImportException catch (e) {
        return e.problem;
      }
      throw StateError('should have failed');
    }

    expect(await problem(403), ImportProblem.refused);
    expect(await problem(404), ImportProblem.missing);
    expect(await problem(200), ImportProblem.noRecipe);
    expect(await problem(500), ImportProblem.offline);
  });

  test('sections survive being edited as text', () {
    const sections = [
      Section(['salt']),
      Section(['1 egg', 'flour'], title: 'Batter'),
    ];
    final back = sectionsFromText(sectionsToText(sections));
    expect(
      [for (final s in back) (s.title, s.lines.join('|'))],
      [(null, 'salt'), ('Batter', '1 egg|flour')],
    );
  });
}
