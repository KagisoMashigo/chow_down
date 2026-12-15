// Shows what Chow Down makes of a recipe page: dart run tools/try_import.dart <link>…
// ignore_for_file: avoid_print
import 'package:chow_down/import/fetcher.dart';

Future<void> main(List<String> links) async {
  for (final link in links) {
    print('\n$link');
    try {
      final r = await fetchRecipe(findLink(link)!);
      print('  ${r.title} · ${r.sourceName} · ${r.author} · serves ${r.servings}');
      print(
        '  ${r.prepMinutes}+${r.cookMinutes}=${r.totalMinutes} min · ${r.tags} · ${r.imageUrl}',
      );
      for (final (name, sections) in [('ingredients', r.ingredients), ('method', r.method)]) {
        for (final s in sections) {
          print('  $name ${s.title ?? ''} (${s.lines.length})');
          for (final l in s.lines.take(3)) {
            print('    ${l.length > 110 ? '${l.substring(0, 110)}…' : l}');
          }
        }
      }
    } on ImportException catch (e) {
      print('  ${e.problem.name}');
    }
  }
}
