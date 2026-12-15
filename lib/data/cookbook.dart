import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../recipe/recipe.dart';
import 'json_file.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Every recipe on this phone, and their photos. This is the real copy: the cloud only
/// mirrors it, so the app works in a kitchen with no signal.
class Cookbook extends ChangeNotifier {
  Cookbook._(this._recipeDir, this._photoDir, this._client);

  final Directory _recipeDir, _photoDir;
  final http.Client _client;
  final _recipes = <String, Recipe>{};
  final _files = <String, JsonFile>{};
  final _fetching = <String, Future<void>>{};

  /// Set by the sync, to hear about changes made here.
  void Function()? onChanged;
  void Function(String id)? onRemoved;

  static Cookbook open(Directory home, {http.Client? client}) {
    final book = Cookbook._(
      Directory(p.join(home.path, 'recipes'))..createSync(recursive: true),
      Directory(p.join(home.path, 'photos'))..createSync(recursive: true),
      client ?? http.Client(),
    );
    for (final f in book._recipeDir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.json')) continue;
      final file = JsonFile(f);
      final json = file.read();
      if (json == null) continue;
      try {
        final recipe = Recipe.fromJson(json);
        book._recipes[recipe.id] = recipe;
        book._files[recipe.id] = file;
      } catch (_) {
        // One recipe that can't be read must not take the others with it.
      }
    }
    return book;
  }

  /// Newest first.
  List<Recipe> get recipes =>
      _recipes.values.toList()..sort((a, b) => b.addedAt.compareTo(a.addedAt));

  bool get isEmpty => _recipes.isEmpty;
  Recipe? byId(String id) => _recipes[id];

  Recipe? bySource(String? url) {
    if (url == null) return null;
    final key = _sourceKey(url);
    return _recipes.values
        .where((r) => r.sourceUrl != null && _sourceKey(r.sourceUrl!) == key)
        .firstOrNull;
  }

  static String _sourceKey(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    return '${uri.host.replaceFirst('www.', '')}${uri.path.replaceFirst(RegExp(r'/+$'), '')}'
        .toLowerCase();
  }

  /// Keeps a recipe, new or changed, and its photo.
  Future<Recipe> save(Recipe recipe) async {
    final saved = recipe.copyWith(updatedAt: DateTime.now());
    await _put(saved);
    onChanged?.call();
    unawaited(keepPhoto(saved.id));
    return saved;
  }

  /// Takes in a recipe from the cloud, exactly as it is there.
  Future<void> receive(Recipe recipe) async {
    final mine = _recipes[recipe.id];
    final samePhoto = mine != null && mine.imageUrl == recipe.imageUrl;
    await _put(recipe.copyWith(photo: () => samePhoto ? mine.photo : null));
    unawaited(keepPhoto(recipe.id));
  }

  Future<void> _put(Recipe recipe) {
    _recipes[recipe.id] = recipe;
    final file = _files[recipe.id] ??= JsonFile(File(p.join(_recipeDir.path, '${recipe.id}.json')));
    final done = file.write(recipe.toJson());
    notifyListeners();
    return done;
  }

  /// The photo stays until the next start, so a deletion can be undone whole.
  Future<void> remove(String id, {bool fromCloud = false}) async {
    if (_recipes.remove(id) == null) return;
    final done = _files.remove(id)?.delete();
    if (!fromCloud) onRemoved?.call(id);
    notifyListeners();
    await done;
  }

  File? photoOf(Recipe recipe) {
    if (recipe.photo == null) return null;
    final file = File(p.join(_photoDir.path, recipe.photo));
    return file.existsSync() ? file : null;
  }

  /// Keeps a copy of the photo from the web, for when the site is gone or there's no signal.
  Future<void> keepPhoto(String id) {
    final recipe = _recipes[id];
    final url = recipe?.imageUrl;
    if (url == null || photoOf(recipe!) != null) return Future.value();
    return _fetching[url] ??= _fetchPhoto(id, url).whenComplete(() {
      _fetching.remove(url); // Not returned: it's this very future, and would wait for itself.
    });
  }

  Future<void> _fetchPhoto(String id, String url) async {
    try {
      final response = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      final type = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 || !type.startsWith('image/')) return;
      await _storePhoto(id, response.bodyBytes, onlyFor: url);
    } catch (_) {
      // The picture still shows from the web, and this is tried again next time.
    }
  }

  /// A photo of one's own. It stays on this phone.
  Future<void> setPhoto(String id, List<int> bytes) async {
    await _storePhoto(id, bytes);
    final recipe = _recipes[id];
    if (recipe != null) await save(recipe.copyWith(imageUrl: () => null));
  }

  Future<void> _storePhoto(String id, List<int> bytes, {String? onlyFor}) async {
    // A new name each time, or the old picture would still be shown from memory.
    final name = '${_uuid.v4()}.img';
    await File(p.join(_photoDir.path, name)).writeAsBytes(bytes, flush: true);
    final now = _recipes[id]; // It may have been changed or deleted meanwhile.
    if (now == null || (onlyFor != null && now.imageUrl != onlyFor)) return;
    await _put(now.copyWith(photo: () => name));
  }

  /// Fetches missing photos and clears out ones nothing uses. Run once, after starting.
  Future<void> tidyPhotos() async {
    final used = {for (final r in _recipes.values) ?r.photo};
    for (final f in _photoDir.listSync().whereType<File>()) {
      if (!used.contains(p.basename(f.path))) await f.delete();
    }
    for (final id in _recipes.keys.toList()) {
      await keepPhoto(id);
    }
  }

  Map<String, dynamic> export() => {
    'app': 'chow_down',
    'version': 2,
    'recipes': [for (final r in recipes) r.copyWith(photo: () => null).toJson()],
  };

  /// Adds what's in an export. Where both have a recipe, the one changed last stays.
  Future<int> import(Map<String, dynamic> json) async {
    if (json['app'] != 'chow_down') throw const FormatException('Not a Chow Down file');
    final incoming = [
      for (final r in json['recipes'] as List) Recipe.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
    var added = 0;
    for (final r in incoming) {
      final mine = _recipes[r.id];
      if (mine != null && !r.updatedAt.isAfter(mine.updatedAt)) continue;
      // An id becomes a file name, so a strange one gets a new id.
      final safe = RegExp(r'^[\w-]{1,64}$').hasMatch(r.id);
      await receive(safe ? r : r.copyWith(id: newId()));
      added++;
    }
    onChanged?.call();
    return added;
  }
}
