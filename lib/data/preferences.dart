import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;

import '../recipe/amounts.dart';
import 'json_file.dart';

class Preferences extends ChangeNotifier {
  Preferences._(this._file, Map<String, dynamic> json)
    : _units = UnitSystem.values.asNameMap()[json['units']] ?? UnitSystem.asWritten,
      _theme = ThemeMode.values.asNameMap()[json['theme']] ?? ThemeMode.system;

  factory Preferences.open(Directory home) {
    final file = JsonFile(File(p.join(home.path, 'preferences.json')));
    return Preferences._(file, file.read() ?? const {});
  }

  final JsonFile _file;
  UnitSystem _units;
  ThemeMode _theme;

  UnitSystem get units => _units;
  set units(UnitSystem value) {
    _units = value;
    _save();
  }

  ThemeMode get theme => _theme;
  set theme(ThemeMode value) {
    _theme = value;
    _save();
  }

  void _save() {
    _file.write({'units': _units.name, 'theme': _theme.name});
    notifyListeners();
  }
}
