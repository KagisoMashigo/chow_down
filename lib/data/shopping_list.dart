import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../recipe/shopping.dart';
import 'cookbook.dart';
import 'json_file.dart';

class ShoppingList extends ChangeNotifier {
  ShoppingList._(this._file, this._lines);

  factory ShoppingList.open(Directory home) {
    final file = JsonFile(File(p.join(home.path, 'shopping.json')));
    return ShoppingList._(file, [
      for (final l in file.read()?['lines'] as List? ?? const [])
        ShoppingLine.fromJson(Map<String, dynamic>.from(l as Map)),
    ]);
  }

  final JsonFile _file;
  List<ShoppingLine> _lines;

  List<ShoppingLine> get lines => List.unmodifiable(_lines);
  int get left =>
      groupShopping(_lines.where((l) => !l.done).toList()).values
          .fold(0, (sum, groups) => sum + groups.length);

  void add(Iterable<String> texts, {String? recipe}) =>
      _set([..._lines, for (final t in texts) ShoppingLine(id: newId(), text: t, recipe: recipe)]);

  void tick(Iterable<ShoppingLine> lines, bool done) {
    final ids = {for (final l in lines) l.id};
    _set([for (final l in _lines) ids.contains(l.id) ? l.ticked(done) : l]);
  }

  void remove(Iterable<ShoppingLine> lines) {
    final ids = {for (final l in lines) l.id};
    _set([
      for (final l in _lines)
        if (!ids.contains(l.id)) l,
    ]);
  }

  /// Puts the list back as it was, for undo.
  void restore(List<ShoppingLine> lines) => _set([...lines]);

  void _set(List<ShoppingLine> lines) {
    _lines = lines;
    _file.write({
      'lines': [for (final l in lines) l.toJson()],
    });
    notifyListeners();
  }
}
