/// Finds the recipe in a web page. Most recipe sites describe theirs in a standard way for
/// search engines (schema.org), so no outside service is needed. Where they don't, the
/// page's own "Ingredients" and "Method" headings are used.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import '../recipe/recipe.dart';

/// A recipe as it was found, before it's anyone's.
class FoundRecipe {
  const FoundRecipe({
    required this.title,
    this.description = '',
    this.author,
    this.sourceName,
    this.sourceUrl,
    this.imageUrl,
    this.prepMinutes,
    this.cookMinutes,
    this.totalMinutes,
    this.servings,
    this.ingredients = const [],
    this.method = const [],
    this.tags = const [],
    this.notes = '',
    this.photo,
  });

  final String title;
  final String description;

  /// The writer's own tips, where a document has them.
  final String notes;

  /// A picture from inside a document. One on the web has an [imageUrl] instead.
  final Uint8List? photo;
  final String? author, sourceName, sourceUrl, imageUrl;
  final int? prepMinutes, cookMinutes, totalMinutes, servings;
  final List<Section> ingredients, method;
  final List<String> tags;

  /// As it is in a file: with its [photo], and no site, unless the file came from a [url].
  FoundRecipe fromFile({Uint8List? photo, Uri? url}) => FoundRecipe(
    title: title,
    description: description,
    author: author,
    sourceName: url?.host.replaceFirst('www.', ''),
    sourceUrl: url?.toString(),
    prepMinutes: prepMinutes,
    cookMinutes: cookMinutes,
    totalMinutes: totalMinutes,
    servings: servings,
    ingredients: ingredients,
    method: method,
    tags: tags,
    notes: notes,
    photo: photo ?? this.photo,
  );

  Recipe toRecipe(String id, DateTime now) => Recipe(
    id: id,
    // On a site it's the "Shakshuka Recipe". In a cookbook it's shakshuka.
    title: title.replaceFirst(RegExp(r'(?<=\S)\s+recipe$', caseSensitive: false), ''),
    description: description,
    author: author,
    sourceName: sourceName,
    sourceUrl: sourceUrl,
    imageUrl: imageUrl,
    prepMinutes: prepMinutes,
    cookMinutes: cookMinutes,
    totalMinutes: totalMinutes,
    servings: servings,
    ingredients: ingredients,
    method: method,
    tags: tags,
    notes: notes,
    addedAt: now,
    updatedAt: now,
  );
}

FoundRecipe? readPage(String source, Uri url) {
  final page = html.parse(source);
  final found = _fromJsonLd(page, url) ?? _fromMicrodata(page, url) ?? _fromHeadings(page, url);
  if (found == null || (found.ingredients.isEmpty && found.method.isEmpty)) return null;
  return found;
}

// --- JSON-LD ---------------------------------------------------------------

FoundRecipe? _fromJsonLd(Document page, Uri url) {
  Map<String, dynamic>? best;
  for (final script in page.querySelectorAll('script')) {
    if (!(script.attributes['type'] ?? '').toLowerCase().contains('ld+json')) continue;
    final data = _lenientJson(script.text);
    for (final node in _nodes(data)) {
      if (!_isType(node, 'recipe')) continue;
      // A page can also list other recipes in brief. The fullest is the real one.
      if (best == null || _fullness(node) > _fullness(best)) best = node;
    }
  }
  if (best == null || _fullness(best) == 0) return null;

  final ingredients = [
    for (final line in _texts(best['recipeIngredient'] ?? best['ingredients']))
      if (tidyIngredient(line) case final t when t.isNotEmpty) t,
  ];
  final method = _instructions(best['recipeInstructions']);
  final title = _text(best['name']) ?? _pageTitle(page);
  if (title == null) return null;
  return FoundRecipe(
    title: title,
    description: _text(best['description']) ?? '',
    author: _names(best['author']).firstOrNull?.split(' | ').first,
    sourceName: _siteName(page, url),
    sourceUrl: url.toString(),
    imageUrl: _image(best['image'], url) ?? _ogImage(page, url),
    prepMinutes: isoMinutes(best['prepTime']),
    cookMinutes: isoMinutes(best['cookTime']),
    totalMinutes: isoMinutes(best['totalTime']),
    servings: _servings(best['recipeYield'] ?? best['yield']),
    ingredients:
        _pluginGroups(page, ingredients) ??
        (ingredients.isEmpty ? const [] : [Section(ingredients)]),
    method: method,
    tags: _tags([best['recipeCategory'], best['recipeCuisine'], best['suitableForDiet']]),
  );
}

int _fullness(Map<String, dynamic> node) =>
    _texts(node['recipeIngredient'] ?? node['ingredients']).length +
    (node['recipeInstructions'] == null ? 0 : 1);

/// Sites get this wrong in all sorts of small ways: comments, line breaks inside strings,
/// commas too many. Worth a second try before giving up.
Object? _lenientJson(String source) {
  var text = source.trim();
  text = text.replaceAll(RegExp(r'^\s*(<!--|//\s*<!\[CDATA\[|<!\[CDATA\[)'), '');
  text = text.replaceAll(RegExp(r'(-->|//\s*\]\]>|\]\]>)\s*;?\s*$'), '');
  try {
    return jsonDecode(text);
  } on FormatException {
    text = text
        .replaceAll(RegExp(r'[\x00-\x1f]+'), ' ')
        .replaceAllMapped(RegExp(r',\s*([}\]])'), (m) => m[1]!)
        .replaceFirst(RegExp(r';\s*$'), '');
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }
}

Iterable<Map<String, dynamic>> _nodes(Object? data, [int depth = 0]) sync* {
  if (depth > 6) return;
  if (data is List) {
    for (final item in data) {
      yield* _nodes(item, depth + 1);
    }
  } else if (data is Map) {
    final node = Map<String, dynamic>.from(data);
    yield node;
    for (final key in const [
      '@graph',
      'mainEntity',
      'mainEntityOfPage',
      'itemListElement',
      'item',
    ]) {
      if (node[key] is Map || node[key] is List) yield* _nodes(node[key], depth + 1);
    }
  }
}

bool _isType(Map<String, dynamic> node, String type) {
  final types = node['@type'];
  return (types is List ? types : [types]).any(
    (t) => t.toString().toLowerCase().split(RegExp('[/:]')).last == type,
  );
}

List<Section> _instructions(Object? data) {
  final sections = <Section>[];
  var loose = <String>[];
  void close() {
    if (loose.isNotEmpty) sections.add(Section(loose));
    loose = [];
  }

  void add(Object? item) {
    if (item is String) {
      loose.addAll(splitSteps(item));
    } else if (item is List) {
      item.forEach(add);
    } else if (item is Map) {
      final node = Map<String, dynamic>.from(item);
      final inside = node['itemListElement'] ?? node['steps'];
      if (_isType(node, 'howtosection') && inside != null) {
        close();
        final lines = _instructions(inside).expand((s) => s.lines).toList();
        if (lines.isNotEmpty) sections.add(Section(lines, title: _text(node['name'])));
      } else if (_text(node['text']) case final text?) {
        loose.addAll(splitSteps(node['text'] is String ? node['text'] as String : text));
      } else if (inside != null) {
        add(inside);
      } else if (_text(node['name']) case final name?) {
        loose.add(name);
      }
    }
  }

  add(data);
  close();
  return sections;
}

/// One blob of text as steps: by paragraph or list item, or by "1. 2. 3." in a run.
List<String> splitSteps(String text) {
  final broken = text
      .replaceAll(RegExp(r'<\s*(br|/p|/li|/div|/h\d)\s*/?>', caseSensitive: false), '\n')
      .replaceAll('\r', '\n');
  var parts = broken.split('\n');
  if (parts.where((p) => p.trim().isNotEmpty).length == 1) {
    final numbered = parts.firstWhere((p) => p.trim().isNotEmpty);
    if (RegExp(r'^\s*1[.)]\s').hasMatch(numbered)) {
      parts = numbered.split(RegExp(r'(?:^|\s)\d{1,2}[.)]\s+(?=[A-Z])'));
    }
  }
  final steps = [
    for (final p in parts)
      if (_cleanStep(p) case final step when step.length > 1) step,
  ];
  return steps.length == 1 && steps.single.length > 320 ? _bySentence(steps.single) : steps;
}

/// A whole method in one paragraph is no use while cooking, so a few sentences at a time.
List<String> _bySentence(String text) {
  final steps = <String>[];
  for (final sentence in text.split(RegExp(r'(?<=[a-z)][.!])\s+(?=[A-Z])'))) {
    if (steps.isNotEmpty && steps.last.length < 110) {
      steps.last = '${steps.last} $sentence';
    } else {
      steps.add(sentence);
    }
  }
  return steps;
}

String _cleanStep(String text) =>
    cleanText(text)
        .replaceFirst(RegExp(r'^(?:step\s*)?\d{1,2}\s*[.):]\s+', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^step\s*\d{1,2}\s*$', caseSensitive: false), '')
        .trim();

/// The popular WordPress recipe cards keep "For the sauce" headings only in their markup.
List<Section>? _pluginGroups(Document page, List<String> flat) {
  for (final (group, name, item) in const [
    ('.wprm-recipe-ingredient-group', '.wprm-recipe-group-name', '.wprm-recipe-ingredient'),
    ('.tasty-recipes-ingredients-body > *', 'h4', 'li'),
    ('.mv-create-ingredients > *', 'h4', 'li'),
  ]) {
    final groups = page.querySelectorAll(group);
    if (groups.length < 2 || group.startsWith('.tasty') || group.startsWith('.mv')) continue;
    final sections = <Section>[];
    var at = 0;
    for (final g in groups) {
      final count = g.querySelectorAll(item).length;
      if (count == 0) continue;
      if (at + count > flat.length) return null;
      final title = cleanText(g.querySelector(name)?.text ?? '').replaceFirst(RegExp(r':$'), '');
      sections.add(Section(flat.sublist(at, at + count), title: title.isEmpty ? null : title));
      at += count;
    }
    // Only if it accounts for every ingredient exactly once.
    if (at == flat.length && sections.length > 1) return sections;
  }
  return null;
}

// --- Microdata -------------------------------------------------------------

FoundRecipe? _fromMicrodata(Document page, Uri url) {
  final root = page
      .querySelectorAll('[itemtype]')
      .where((e) => e.attributes['itemtype']!.toLowerCase().trim().endsWith('schema.org/recipe'))
      .firstOrNull;
  if (root == null) return null;
  List<Element> all(String prop) => root
      .querySelectorAll('[itemprop]')
      .where((e) => e.attributes['itemprop']!.split(' ').contains(prop))
      .toList();
  String? value(String prop) {
    final e = all(prop).firstOrNull;
    if (e == null) return null;
    final v = cleanText(e.attributes['content'] ?? e.attributes['datetime'] ?? e.text);
    return v.isEmpty ? null : v;
  }

  final ingredients = [
    for (final e in [...all('recipeIngredient'), ...all('ingredients')])
      if (tidyIngredient(cleanText(e.text)) case final t when t.isNotEmpty) t,
  ];
  final steps = [
    for (final e in all('recipeInstructions')) ..._listItems(e) ?? splitSteps(e.innerHtml),
  ];
  final title = value('name') ?? _pageTitle(page);
  if (title == null || (ingredients.isEmpty && steps.isEmpty)) return null;
  final image = all('image').firstOrNull;
  return FoundRecipe(
    title: title,
    description: value('description') ?? '',
    author: value('author'),
    sourceName: _siteName(page, url),
    sourceUrl: url.toString(),
    imageUrl:
        _image(image?.attributes['src'] ?? image?.attributes['content'], url) ??
        _ogImage(page, url),
    prepMinutes: isoMinutes(value('prepTime')),
    cookMinutes: isoMinutes(value('cookTime')),
    totalMinutes: isoMinutes(value('totalTime')),
    servings: _servings(value('recipeYield')),
    ingredients: ingredients.isEmpty ? const [] : [Section(ingredients)],
    method: steps.isEmpty ? const [] : [Section(steps)],
    tags: _tags([value('recipeCategory'), value('recipeCuisine')]),
  );
}

List<String>? _listItems(Element e) {
  final items = e.querySelectorAll('li');
  if (items.isEmpty) return null;
  return [
    for (final li in items)
      if (_cleanStep(li.text) case final t when t.isNotEmpty) t,
  ];
}

// --- Headings --------------------------------------------------------------

final _ingredientsHeading = RegExp(
  r'^(the\s+)?ingredients?( list)?\s*:?$|^what you.ll need\s*:?$|^you will need\s*:?$',
  caseSensitive: false,
);
final _methodHeading = RegExp(
  r'^(the\s+)?(method|instructions?|directions?|procedure|preparation|steps|how to make( it| this)?|cooking instructions)\s*:?$',
  caseSensitive: false,
);

FoundRecipe? _fromHeadings(Document page, Uri url) {
  final title = _pageTitle(page);
  if (title == null) return null;
  List<Section> under(RegExp heading) {
    for (final h in page.querySelectorAll('h1, h2, h3, h4, h5, strong, b')) {
      // "Ingredients [edit | edit source]" on a wiki is still the ingredients.
      final text = cleanText(h.text).replaceFirst(RegExp(r'\s*\[.*$'), '');
      if (!heading.hasMatch(text)) continue;
      final sections = _sectionsAfter(h, heading);
      if (sections.isNotEmpty) return sections;
    }
    return const [];
  }

  final ingredients = under(_ingredientsHeading);
  final method = under(_methodHeading);
  // One without the other is more likely a blog post than a recipe.
  if (ingredients.isEmpty || method.isEmpty) return null;
  return FoundRecipe(
    title: title,
    sourceName: _siteName(page, url),
    sourceUrl: url.toString(),
    imageUrl: _ogImage(page, url),
    ingredients: ingredients,
    method: method,
  );
}

/// The lists after a heading, up to the next big one.
List<Section> _sectionsAfter(Element heading, RegExp own) {
  final sections = <Section>[];
  final level = int.tryParse(heading.localName!.replaceFirst('h', '')) ?? 6;
  String? title;
  // The heading may be wrapped, with its list beside the wrapper.
  Element? from = heading;
  for (var up = 0; up < 3 && from != null; up++, from = from.parent) {
    for (var e = from.nextElementSibling; e != null; e = e.nextElementSibling) {
      final h = RegExp(r'^h\d$').hasMatch(e.localName!) ? e : e.querySelector('h1, h2, h3, h4, h5');
      if (h != null && e.querySelector('li') == null) {
        final text = cleanText(h.text).replaceFirst(RegExp(r'\s*\[.*$'), '');
        if (int.parse(h.localName!.substring(1)) <= level ||
            _ingredientsHeading.hasMatch(text) ||
            _methodHeading.hasMatch(text)) {
          return sections;
        }
        title = text.replaceFirst(RegExp(r':$'), '');
        continue;
      }
      final items = e.localName == 'li' ? null : _listItems(e);
      if (items != null && items.isNotEmpty) {
        sections.add(Section(items, title: title));
        title = null;
      } else if (own == _methodHeading && e.localName == 'p' && e.text.trim().length > 20) {
        sections.add(Section(splitSteps(e.innerHtml)));
      }
    }
    if (sections.isNotEmpty) break;
  }
  return sections;
}

// --- Small parts -----------------------------------------------------------

/// Text without markup. Entities are sometimes escaped twice, so it's read twice.
String cleanText(String text) {
  var t = text;
  for (var i = 0; i < 2 && (t.contains('<') || t.contains('&')); i++) {
    t = html.parseFragment(t).text ?? t;
  }
  return t.replaceAll(RegExp('[​﻿]'), '').replaceAll(RegExp(r'[\s ]+'), ' ').trim();
}

/// Recipe cards glue an ingredient to its note: "yoghurt (, full fat)", "salt ((Note 4))".
String tidyIngredient(String line) => line
    .replaceAll(RegExp(r'\(\s*\(\s*'), '(')
    .replaceAll(RegExp(r'\)\s*\)'), line.contains(RegExp(r'\(\s*\(')) ? ')' : '))')
    .replaceAll(RegExp(r'\(\s*[,;]\s*'), '(')
    .replaceAll(RegExp(r'\(\s*\)'), '')
    .replaceAll(RegExp(r',\s*\((?=[a-z])'), ' (')
    .replaceAllMapped(RegExp(r'\s+([,;)])'), (m) => m[1]!)
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

String? _text(Object? value) {
  final v = switch (value) {
    final List l when l.isNotEmpty => _text(l.first),
    final Map m => _text(m['@value'] ?? m['name']),
    final String s => cleanText(s),
    final num n => '$n',
    _ => null,
  };
  return v == null || v.isEmpty ? null : v;
}

List<String> _texts(Object? value) => switch (value) {
  final List l => [for (final v in l) ..._texts(v)],
  final String s => [
    for (final line in s.split('\n'))
      if (cleanText(line) case final t when t.isNotEmpty) t,
  ],
  _ => [?_text(value)],
};

List<String> _names(Object? value) => switch (value) {
  final List l => [for (final v in l) ..._names(v)],
  // Some sites give the author as a link to their profile.
  _ => [if (_text(value) case final t? when !t.startsWith('http')) t],
};

String? _image(Object? value, Uri page) {
  final String? found = switch (value) {
    final List l => _biggest([for (final v in l) ?_image(v, page)]),
    final Map m => _image(m['url'] ?? m['contentUrl'] ?? m['@id'], page),
    final String s when s.trim().isNotEmpty => s.trim(),
    _ => null,
  };
  if (found == null) return null;
  final uri = Uri.tryParse(found);
  if (uri == null) return null;
  final full = page.resolveUri(uri);
  // Both phones refuse plain http, and these sites all have https by now.
  if (full.scheme == 'http') return full.replace(scheme: 'https').toString();
  return full.scheme == 'https' ? full.toString() : null;
}

/// Sites offer the photo in several sizes, with the size in its address.
String? _biggest(List<String> images) {
  int size(String url) {
    final m = RegExp(
      r'(\d{2,4})(?:x|,|%2C)(\d{2,4})',
      caseSensitive: false,
    ).allMatches(url).lastOrNull;
    return m == null ? 1200 : int.parse(m[1]!);
  }

  return images.isEmpty ? null : images.reduce((a, b) => size(b) > size(a) ? b : a);
}

String? _meta(Document page, String property) {
  final v = page
      .querySelector('meta[property="$property"], meta[name="$property"]')
      ?.attributes['content'];
  return v == null || v.trim().isEmpty ? null : cleanText(v);
}

String? _ogImage(Document page, Uri url) => _image(_meta(page, 'og:image'), url);

String? _pageTitle(Document page) {
  final title =
      _meta(page, 'og:title') ??
      cleanText(page.querySelector('h1')?.text ?? page.querySelector('title')?.text ?? '');
  final short = title.split(RegExp(r'\s+[|–—]\s+')).first.trim();
  return short.isEmpty ? null : short;
}

String _siteName(Document page, Uri url) =>
    _meta(page, 'og:site_name') ?? url.host.replaceFirst('www.', '');

/// Minutes in "PT1H30M". Some sites write "P0DT0H45M", or just "45 minutes".
int? isoMinutes(Object? value) {
  if (value is List) return value.isEmpty ? null : isoMinutes(value.first);
  final text = value?.toString().toUpperCase().trim() ?? '';
  final m = RegExp(r'^P(?:(\d+)D)?(?:T(?:([\d.]+)H)?(?:([\d.]+)M)?(?:[\d.]+S)?)?$')
      .firstMatch(text);
  double part(String? s) => double.tryParse(s ?? '') ?? 0;
  final total = m != null
      ? part(m[1]) * 1440 + part(m[2]) * 60 + part(m[3])
      : part(RegExp(r'([\d.]+)\s*H').firstMatch(text)?[1]) * 60 +
            part(RegExp(r'([\d.]+)\s*M').firstMatch(text)?[1]);
  return total < 1 ? null : total.round();
}

int? _servings(Object? value) {
  final options = value is List ? value : [value];
  for (final o in options) {
    final n = RegExp(r'\d+').firstMatch(_text(o) ?? '')?[0];
    if (n != null) {
      final count = int.parse(n);
      if (count > 0 && count <= 200) return count;
    }
  }
  return null;
}

List<String> _tags(List<Object?> values) {
  final tags = <String>{};
  for (final text in values.expand(_texts)) {
    for (final part in text.split(',')) {
      final tag = part
          .trim()
          .replaceFirst(RegExp(r'^https?://schema\.org/'), '')
          .replaceAllMapped(RegExp(r'(?<=[a-z])Diet$'), (_) => '')
          .replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ')
          .toLowerCase();
      if (tag.isNotEmpty && tag.length <= 24) tags.add(tag);
    }
  }
  return tags.take(6).toList();
}
