import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/cookbook.dart';
import '../data/json_file.dart';
import 'cloud_format.dart';

enum SyncState { idle, working, upToDate, failed }

/// Keeps the cookbook and its copy in the cloud the same, for whoever is signed in.
///
/// For each recipe it remembers which document it's in and the version both sides had. So
/// a recipe missing from the cloud was either deleted on another phone, or never sent.
class CloudSync extends ChangeNotifier {
  CloudSync(this._book, Directory home, this._db)
    : _file = JsonFile(File(p.join(home.path, 'sync.json'))) {
    final json = _file.read() ?? const {};
    _uid = json['uid'] as String?;
    _known = {
      for (final e in (json['known'] as Map? ?? const {}).entries)
        e.key as String: _Known(
          (e.value as Map)['doc'] as String,
          DateTime.parse(e.value['at'] as String),
        ),
    };
    _removed = {...(json['removed'] as List? ?? const []).cast<String>()};
    _book.onChanged = soon;
    _book.onRemoved = _onRemoved;
  }

  final Cookbook _book;
  final FirebaseFirestore Function() _db;
  final JsonFile _file;
  String? _uid;
  String? _signedIn;
  late Map<String, _Known> _known;
  late Set<String> _removed;
  Timer? _soon;
  Future<void>? _running;
  bool _again = false;
  DateTime? lastSynced;
  SyncState state = SyncState.idle;

  static const _patience = Duration(seconds: 25);

  Future<void> signedIn(String uid) async {
    _signedIn = uid;
    if (_uid != uid) {
      // Another account has its own copies, so nothing here has been sent to it yet.
      _uid = uid;
      _known = {};
      _removed = {};
      await _remember();
    }
    await sync();
  }

  void signedOut() {
    _signedIn = null;
    _soon?.cancel();
    _set(SyncState.idle);
  }

  /// The account and its recipes in the cloud are gone. The ones here stay.
  Future<void> deleteCloudCopy() async {
    final uid = _signedIn;
    if (uid == null) return;
    // Version 1 also kept edits apart, though it never showed them.
    for (final place in [_recipes(uid), _db().collection('users/$uid/edited_recipes')]) {
      final docs = await place.get(const GetOptions(source: Source.server)).timeout(_patience);
      for (final d in docs.docs) {
        await d.reference.delete().timeout(_patience);
      }
    }
    _known = {};
    _removed = {};
    _uid = null;
    await _remember();
  }

  /// After a short pause, so a run of small changes is sent once.
  void soon() {
    if (_signedIn == null) return;
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 3), sync);
  }

  /// When the app is opened again: only if it's been a while.
  void refresh() {
    final last = lastSynced;
    if (last == null || DateTime.now().difference(last) > const Duration(minutes: 10)) sync();
  }

  Future<void> sync() {
    if (_signedIn == null) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    _set(SyncState.working);
    do {
      _again = false;
      final uid = _signedIn;
      if (uid == null) return;
      try {
        await _once(uid);
        if (_signedIn == uid) {
          lastSynced = DateTime.now();
          _set(SyncState.upToDate);
        }
      } catch (e) {
        debugPrint('Sync: $e');
        if (_signedIn == uid) _set(SyncState.failed);
        return;
      }
    } while (_again);
  }

  CollectionReference<Map<String, dynamic>> _recipes(String uid) =>
      _db().collection('users/$uid/saved_recipes');

  Future<void> _once(String uid) async {
    final cloud = _recipes(uid);
    // From the server or not at all: an empty answer from a cache would look like
    // everything had been deleted.
    final snapshot = await cloud.get(const GetOptions(source: Source.server)).timeout(_patience);
    final docs = {for (final d in snapshot.docs) d.id: d.data()};

    for (final id in _removed.toList()) {
      if (docs.containsKey(id)) await cloud.doc(id).delete().timeout(_patience);
      docs.remove(id);
      _removed.remove(id);
      await _remember();
    }

    final seen = <String>{};
    for (final MapEntry(key: docId, value: data) in docs.entries) {
      final theirs = fromCloud(docId, data);
      if (theirs == null) continue;
      if (_signedIn != uid) return;
      // Two documents for one recipe: the first is enough.
      if (!seen.add(theirs.id)) continue;
      // Deleted here while this was running.
      if (_removed.contains(docId)) continue;
      final mine = _book.byId(theirs.id);
      if (mine == null || theirs.updatedAt.isAfter(mine.updatedAt)) {
        await _book.receive(theirs);
        _known[theirs.id] = _Known(docId, theirs.updatedAt);
      } else if (mine.updatedAt.isAfter(theirs.updatedAt)) {
        await cloud
            .doc(docId)
            .set(
              toCloud(mine, number: data['id'] is int ? data['id'] as int : numberFor(mine.id)),
              SetOptions(merge: true),
            )
            .timeout(_patience);
        _known[mine.id] = _Known(docId, mine.updatedAt);
      } else {
        _known[mine.id] = _Known(docId, mine.updatedAt);
      }
    }

    for (final recipe in _book.recipes) {
      if (seen.contains(recipe.id)) continue;
      if (_signedIn != uid) return;
      final mine = _book.byId(recipe.id);
      if (mine == null) continue;
      final known = _known[mine.id];
      if (known != null && docs.containsKey(known.doc)) continue; // There, but unreadable.
      if (known != null && !mine.updatedAt.isAfter(known.at)) {
        _known.remove(mine.id);
        await _book.remove(mine.id, fromCloud: true);
        continue;
      }
      final number = numberFor(mine.id);
      final docId = known?.doc ?? '$number';
      await cloud.doc(docId).set(toCloud(mine, number: number)).timeout(_patience);
      _known[mine.id] = _Known(docId, mine.updatedAt);
      await _remember();
    }
    await _remember();
  }

  void _onRemoved(String id) {
    final known = _known.remove(id);
    if (known != null) _removed.add(known.doc);
    _remember();
    soon();
  }

  Future<void> _remember() => _file.write({
    'uid': ?_uid,
    'known': {
      for (final e in _known.entries)
        e.key: {'doc': e.value.doc, 'at': e.value.at.toUtc().toIso8601String()},
    },
    'removed': _removed.toList(),
  });

  void _set(SyncState value) {
    state = value;
    notifyListeners();
  }
}

class _Known {
  const _Known(this.doc, this.at);
  final String doc;
  final DateTime at;
}
