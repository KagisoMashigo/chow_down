import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'json_file.dart';

/// Rings when the app isn't looking. Separate, so tests don't need a phone.
abstract class Alarm {
  /// False if it can't be relied on to ring on time.
  Future<bool> set(int id, DateTime at, String title, String body);
  Future<void> cancel(int id);

  /// Asks for whatever is missing to ring on time.
  Future<void> askToRingOnTime();
}

class KitchenTimer {
  const KitchenTimer({
    required this.id,
    required this.label,
    required this.total,
    this.recipeId,
    this.endsAt,
    this.left = Duration.zero,
  });

  final int id;

  /// What it's for: "Simmer for 20 minutes".
  final String label;
  final Duration total;
  final String? recipeId;

  /// Null while paused.
  final DateTime? endsAt;

  /// What was left when it was paused.
  final Duration left;

  bool get paused => endsAt == null;

  Duration remaining(DateTime now) {
    if (paused) return left;
    final d = endsAt!.difference(now);
    return d.isNegative ? Duration.zero : d;
  }

  bool rang(DateTime now) => !paused && !endsAt!.isAfter(now);

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'total': total.inSeconds,
    'recipeId': ?recipeId,
    'endsAt': ?endsAt?.toUtc().toIso8601String(),
    'left': left.inSeconds,
  };

  factory KitchenTimer.fromJson(Map<String, dynamic> json) => KitchenTimer(
    id: json['id'] as int,
    label: json['label'] as String,
    total: Duration(seconds: json['total'] as int),
    recipeId: json['recipeId'] as String?,
    endsAt: json['endsAt'] == null ? null : DateTime.parse(json['endsAt'] as String),
    left: Duration(seconds: json['left'] as int? ?? 0),
  );
}

/// Timers carry on wherever you are in the app, and after it's closed.
class Timers extends ChangeNotifier {
  Timers._(this._file, this._alarm, this._timers, this._now) {
    _watch();
  }

  factory Timers.open(Directory home, Alarm alarm, {DateTime Function() now = DateTime.now}) {
    final file = JsonFile(File(p.join(home.path, 'timers.json')));
    final timers = [
      for (final t in file.read()?['timers'] as List? ?? const [])
        KitchenTimer.fromJson(Map<String, dynamic>.from(t as Map)),
    ];
    // One that rang hours ago is no use to anyone now.
    timers.removeWhere((t) => !t.paused && now().difference(t.endsAt!) > const Duration(hours: 1));
    return Timers._(file, alarm, timers, now);
  }

  final JsonFile _file;
  final Alarm _alarm;
  final List<KitchenTimer> _timers;
  final DateTime Function() _now;
  final _rung = <int>{};
  Timer? _tick;

  /// Set when the phone might hold timers back, so the app can offer to fix it.
  bool mayBeLate = false;

  List<KitchenTimer> get all => List.unmodifiable(_timers);
  DateTime get now => _now();

  KitchenTimer? running(String? recipeId, String label) =>
      _timers.where((t) => t.recipeId == recipeId && t.label == label).firstOrNull;

  Future<void> start(String label, Duration total, {String? recipeId}) async {
    final id = _timers.fold(0, (top, t) => t.id > top ? t.id : top) + 1;
    final timer = KitchenTimer(
      id: id,
      label: label,
      total: total,
      recipeId: recipeId,
      endsAt: _now().add(total), //
    );
    _timers.add(timer);
    _changed();
    await _ring(timer);
  }

  Future<void> pause(int id) async {
    final i = _index(id);
    if (i < 0 || _timers[i].paused) return;
    final t = _timers[i];
    _timers[i] = KitchenTimer(
      id: id,
      label: t.label,
      total: t.total,
      recipeId: t.recipeId,
      left: t.remaining(_now()), //
    );
    _changed();
    await _alarm.cancel(id);
  }

  Future<void> resume(int id) => _runFor(id, (t) => t.left);

  /// More time, whether it's still going or has rung.
  Future<void> addMinute(int id) =>
      _runFor(id, (t) => t.remaining(_now()) + const Duration(minutes: 1));

  Future<void> _runFor(int id, Duration Function(KitchenTimer) left) async {
    final i = _index(id);
    if (i < 0) return;
    final t = _timers[i];
    final d = left(t);
    _rung.remove(id);
    _timers[i] = KitchenTimer(
      id: id,
      label: t.label,
      total: d > t.total ? d : t.total,
      recipeId: t.recipeId,
      endsAt: _now().add(d),
    );
    _changed();
    await _ring(_timers[i]);
  }

  Future<void> stop(int id) async {
    _timers.removeWhere((t) => t.id == id);
    _rung.remove(id);
    _changed();
    await _alarm.cancel(id);
  }

  Future<void> askToRingOnTime() async {
    await _alarm.askToRingOnTime();
    mayBeLate = false;
    notifyListeners();
  }

  int _index(int id) => _timers.indexWhere((t) => t.id == id);

  Future<void> _ring(KitchenTimer t) async {
    final onTime = await _alarm.set(t.id, t.endsAt!, 'Time’s up', t.label);
    if (mayBeLate == onTime) {
      mayBeLate = !onTime;
      notifyListeners();
    }
  }

  void _changed() {
    _file.write({
      'timers': [for (final t in _timers) t.toJson()],
    });
    _watch();
    notifyListeners();
  }

  void _watch() {
    final going = _timers.any((t) => !t.paused && !_rung.contains(t.id));
    if (!going) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    }
  }

  void _onTick() {
    for (final t in _timers) {
      if (t.rang(_now()) && _rung.add(t.id)) HapticFeedback.heavyImpact();
    }
    _watch();
    notifyListeners();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}

/// "4:05", "1:20:00".
String clock(Duration d) {
  // Rounded up, so a timer shows 0:00 only when it's done.
  final s = (d.inMilliseconds / 1000).ceil();
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600;
  return h > 0 ? '$h:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}
