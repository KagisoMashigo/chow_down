import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:chow_down/import/document_reader.dart';
import 'package:chow_down/import/fetcher.dart';
import 'package:chow_down/import/page_layout.dart';
import 'package:chow_down/import/page_reader.dart';
import 'package:chow_down/import/text_reader.dart';
import 'package:chow_down/recipe/recipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Uint8List _file(String name) => File('test/documents/$name').readAsBytesSync();

List<(String?, String)> _parts(List<Section> sections) => [
  for (final s in sections) (s.title, s.lines.join(' | ')),
];

String _p(String text, {String? style, String? list}) =>
    '<w:p><w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}'
    '${list == null ? '' : '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$list"/></w:numPr>'}</w:pPr>'
    '<w:r><w:t>$text</w:t></w:r></w:p>';

Uint8List _word(String body, {Uint8List? photo}) {
  const w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
  final zip = Archive()
    ..addFile(
      ArchiveFile.string('word/document.xml', '<w:document $w><w:body>$body</w:body></w:document>'),
    )
    ..addFile(
      ArchiveFile.string(
        'word/numbering.xml',
        '<w:numbering $w>'
            '<w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:numFmt w:val="bullet"/></w:lvl></w:abstractNum>'
            '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:numFmt w:val="decimal"/></w:lvl></w:abstractNum>'
            '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
            '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num></w:numbering>',
      ),
    );
  if (photo != null) zip.addFile(ArchiveFile.bytes('word/media/image1.png', photo));
  return ZipEncoder().encodeBytes(zip);
}

Future<ImportProblem> _problem(Future<List<FoundRecipe>> Function() read) async {
  try {
    await read();
  } on ImportException catch (e) {
    return e.problem;
  }
  throw StateError('should have failed');
}

void main() {
  test('reads a PDF with columns, wrapped lines, notes and a photo', () async {
    final r = (await readDocument(_file('columns.pdf'), name: 'x.pdf')).single;
    expect((r.title, r.servings, r.totalMinutes), ('Gran\'s chicken curry', 4, 60));
    expect(r.description, startsWith('A warming curry'));
    expect(_parts(r.ingredients), [
      (
        null,
        '600g chicken thighs, boneless and cut into bite-sized chunks | 2 onions, finely sliced | '
            '400ml coconut milk | 1 tbsp oil',
      ),
      ('For the paste', '4 garlic cloves | 1 thumb ginger | 2 tsp garam masala'),
    ]);
    final method = r.method.single.lines;
    expect(method, hasLength(4));
    expect(method.first, startsWith('Blitz everything'));
    expect(method.first, endsWith('get on with the chicken.'));
    expect(method.last, 'Pour in the coconut milk and simmer for 30 minutes.');
    expect(r.notes, 'Freezes well for up to three months.');
    expect(r.photo!.take(2), [0xFF, 0xD8]); // A JPEG.
  });

  test('reads a table of amounts and unnumbered steps', () async {
    final r = (await readDocument(_file('table.pdf'))).single;
    expect(r.ingredients.single.lines, [
      '225g butter, softened',
      '225g caster sugar',
      '4 eggs',
      '225g self-raising flour',
      '1 lemon, zested',
    ]);
    expect(r.method.single.lines, hasLength(3));
    expect(r.photo, isNull);
  });

  test('finds each recipe in a book', () async {
    final found = await readDocument(_file('book.pdf'));
    expect([for (final r in found) (r.title, r.servings)], [('Apple pie', 6), ('Leek soup', 2)]);
    expect(found.last.ingredients.single.lines, ['3 leeks', '1 potato']);
    expect(found.first.method.single.lines.last, 'Fill with apples and bake for 40 minutes.');
  });

  test('reads a Word document, its lists, tables and photo', () async {
    final r = (await readDocument(
      _word(
        '${_p('Rice pudding', style: 'Title')}${_p('Serves 4')}'
        '${_p('Ingredients', style: 'Heading2')}${_p('100g pudding rice', list: '1')}'
        '<w:tbl><w:tr><w:tc>${_p('1 litre')}</w:tc><w:tc>${_p('milk')}</w:tc></w:tr></w:tbl>'
        '${_p('Topping', style: 'Heading3')}${_p('1 tsp nutmeg', list: '1')}'
        '${_p('Method', style: 'Heading2')}${_p('Simmer.', list: '2')}${_p('Bake for 1 hour.', list: '2')}',
        photo: _file('dish.png'),
      ),
      name: 'x.docx',
    )).single;
    expect((r.title, r.servings), ('Rice pudding', 4));
    expect(_parts(r.ingredients), [
      (null, '100g pudding rice | 1 litre milk'),
      ('Topping', '1 tsp nutmeg'),
    ]);
    expect(r.method.single.lines, ['Simmer.', 'Bake for 1 hour.']);
    expect(r.photo, isNotNull);
  });

  test('a recipe without a name gets the file’s', () async {
    final r = (await readDocument(
      utf8.encode('Ingredients\n2 eggs\nMethod\nBoil for 6 minutes.'),
      name: 'Soft_boiled eggs.txt',
    )).single;
    expect(r.title, 'Soft boiled eggs');
  });

  test('reads a saved web page', () async {
    final r = (await readDocument(
      utf8.encode(
        '<!DOCTYPE html><h1>Toast</h1><h2>Ingredients</h2><ul><li>1 slice bread</li></ul>'
        '<h2>Method</h2><ol><li>Toast the bread.</li></ol>',
      ),
    )).single;
    expect((r.title, r.sourceUrl, r.sourceName), ('Toast', null, null));
  });

  test('says what’s wrong with a file', () async {
    expect(await _problem(() => readDocument(_file('locked.pdf'))), ImportProblem.lockedFile);
    expect(await _problem(() => readDocument(_file('scan.pdf'))), ImportProblem.picturesOnly);
    expect(await _problem(() => readDocument(_file('dish.png'))), ImportProblem.badFile);
    expect(await _problem(() => readDocument(Uint8List(0))), ImportProblem.badFile);
    expect(
      await _problem(() => readDocument(utf8.encode('%PDF-1.4 and then nonsense'))),
      ImportProblem.badFile,
    );
    expect(
      await _problem(() => readDocument(utf8.encode('Dear Sir'))),
      ImportProblem.noRecipeInFile,
    );
  });

  test('a link can lead to a PDF', () async {
    final found = await fetchRecipes(
      Uri.parse('https://www.a.example/files/book.pdf'),
      client: MockClient((_) async => http.Response.bytes(_file('book.pdf'), 200)),
    );
    expect(found, hasLength(2));
    expect(
      (found.first.sourceName, found.first.sourceUrl),
      ('a.example', 'https://www.a.example/files/book.pdf'),
    );
  });

  test('tells amounts from what they’re of', () {
    for (final t in ['225g', '350g (12oz)', '½ tsp', '105ml (3½ fl oz)', '1 handful', 'pinch']) {
      expect(isAmount(t), isTrue, reason: t);
    }
    for (final t in ['2 eggs', 'butter', 'small onions', '1 tsp salt']) {
      expect(isAmount(t), isFalse, reason: t);
    }
  });

  test('a step that starts with “Cook” is still a step', () {
    final r = readText(
      'Rice\nPrep: 5 minutes | Cook: 10 minutes | Total: 15 minutes\nIngredients\n1 cup rice\n'
      'Method\n1. Cook 10 minutes\n2. Cook the rest, then prep the salad',
    )!;
    expect(r.totalMinutes, 15);
    expect(r.method.single.lines, ['Cook 10 minutes', 'Cook the rest, then prep the salad']);
  });
}
