// Shows what Chow Down makes of a recipe page or a document:
//   dart run tools/try_import.dart <link or file>…
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:chow_down/import/document_reader.dart';
import 'package:chow_down/import/fetcher.dart';
import 'package:chow_down/import/page_reader.dart';

Future<void> main(List<String> from) async {
  for (final f in from) {
    print('\n$f');
    try {
      final file = File(f);
      final found = file.existsSync()
          ? await readDocument(await file.readAsBytes(), name: f)
          : await fetchRecipes(findLink(f)!);
      found.forEach(_show);
    } on ImportException catch (e) {
      print('  ${e.problem.name}');
    }
  }
  exit(0); // The PDF reader would wait for more.
}

void _show(FoundRecipe r) {
  print('  ${r.title} · ${r.sourceName} · ${r.author} · serves ${r.servings}');
  print(
    '  ${r.prepMinutes}+${r.cookMinutes}=${r.totalMinutes} min · ${r.tags} · '
    '${r.imageUrl ?? '${r.photo?.length} bytes'}',
  );
  for (final (name, sections) in [('ingredients', r.ingredients), ('method', r.method)]) {
    for (final s in sections) {
      print('  $name ${s.title ?? ''} (${s.lines.length})');
      for (final l in Platform.environment['ALL'] != null ? s.lines : s.lines.take(3)) {
        print('    ${l.length > 110 ? '${l.substring(0, 110)}…' : l}');
      }
    }
  }
  if (r.notes.isNotEmpty) print('  notes: ${r.notes}');
}
