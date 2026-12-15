import 'dart:convert';
import 'dart:io';

/// A small JSON file that is either the old version or the new one, never half of each.
class JsonFile {
  JsonFile(this.file);

  final File file;
  Future<void> _last = Future.value();

  Map<String, dynamic>? read() {
    if (!file.existsSync()) return null;
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } on FormatException {
      _setAside();
    } on TypeError {
      _setAside();
    }
    return null;
  }

  /// Kept rather than deleted: it may be someone's only copy.
  void _setAside() => file.renameSync('${file.path}.unreadable');

  /// Writes follow each other, so the last one asked for is the one that stays.
  Future<void> write(Map<String, dynamic> json) {
    final text = jsonEncode(json);
    return _last = _last.catchError((_) {}).then((_) async {
      final next = File('${file.path}.new');
      await next.writeAsString(text, flush: true);
      await next.rename(file.path);
    });
  }

  Future<void> delete() => _last = _last.catchError((_) {}).then((_) async {
    if (await file.exists()) await file.delete();
  });
}
