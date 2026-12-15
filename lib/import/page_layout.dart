/// Puts the words on a printed page back in the order a person reads them. A PDF only says where
/// each letter goes, so columns, wrapped lines and headings have to be worked out from that.
library;

import 'dart:math';

import '../recipe/amounts.dart';
import 'text_reader.dart';

/// A line of a document, whole: a paragraph that was wrapped is one line again.
class DocLine {
  const DocLine(this.text, {this.size = 1, this.page = 0});

  final String text;

  /// Of its letters, where 1 is the document's ordinary text.
  final double size;
  final int page;

  /// Set big enough to be the name of a dish.
  bool get isBig => size >= 1.3 && text.length <= 100 && _letters.hasMatch(text);

  @override
  String toString() => '$page ${size.toStringAsFixed(2)} $text';
}

final _letters = RegExp(r'\p{L}.*\p{L}.*\p{L}', unicode: true);

/// A word and where it is. Measured from the top left of the page.
class Word {
  Word(this.text, this.left, this.right, this.base, this.size);

  final String text;
  final double left, right;

  /// Where its letters stand, and how tall a capital is.
  final double base, size;
}

/// A run of words on one line, with no big gap in it.
class _Piece {
  _Piece(this.words)
    : text = words.map((w) => w.text).join(' '),
      left = words.first.left,
      right = words.map((w) => w.right).reduce(max),
      size = _median([for (final w in words) w.size]);

  final List<Word> words;
  final String text;
  final double left, right, size;

  double get base => words.first.base;
  double get firstWord => words.first.right - words.first.left;
}

typedef _Row = List<_Piece>;

double _median(List<double> of) => (of..sort())[of.length ~/ 2];

final _marker = RegExp(
  r'^(?:[•·▪◦‣●○■□▢☐✓–*-]|(?:step\s*)?\d{1,2}[.):]|step\s*\d{1,2})$',
  caseSensitive: false,
);
final _numbered = RegExp(r'^\d{1,2}\s+\p{Lu}', unicode: true);
final _serves = RegExp(r'\bserves\s+\d+(\s*[–-]\s*\d+)?$', caseSensitive: false);
final _startsMarked = RegExp(
  r'^(?:[•·▪◦‣●○■□▢☐✓*]|[–-]\s|\d{1,2}[.)]\s|step\s*\d)',
  caseSensitive: false,
);

final _measures = RegExp(
  r'(?<=^|\W|\d)(fl\.? ?oz|handfuls?|pinch(es)?|dash(es)?|cloves?|slices?|sprigs?|knobs?|bunch(es)?|'
  r'small|medium|large|heaped|level|tins?|cans?|pieces?|cm|inch(es)?|about|approx)(?=$|\W)',
  caseSensitive: false,
);

/// Nothing but amounts: "225g", "350g (12oz)".
bool isAmount(String text) {
  final plain = text.replaceAll(_measures, ' ').trim();
  if (plain.isEmpty) return text.isNotEmpty;
  final line = ParsedLine(plain);
  if (line.amount == null) return false;
  final rest = line.rest.trim().replaceAll(RegExp(r'^\(|\)$'), '').trim();
  return rest.isEmpty || rest.length < plain.length && isAmount(rest);
}

/// The words of every page, as lines. Running heads, page numbers and web addresses that a browser
/// prints around a page are left out.
List<DocLine> readLayout(List<({double height, List<Word> words})> pages) {
  final sizes = [
    for (final p in pages)
      for (final w in p.words) w.size,
  ];
  if (sizes.isEmpty) return const [];
  final body = _median(sizes);

  final rows = [for (final p in pages) _rows(p.words)];
  final edges = <String, int>{};
  String key(_Row row) => row.map((p) => p.text).join(' ').replaceAll(RegExp(r'\d+'), '#');
  bool atEdge(_Row row, double height) =>
      row.first.base < height * .08 || row.first.base > height * .92;
  for (final (i, page) in rows.indexed) {
    for (final k in {for (final r in page.where((r) => atEdge(r, pages[i].height))) key(r)}) {
      edges[k] = (edges[k] ?? 0) + 1;
    }
  }
  return [
    for (final (i, page) in rows.indexed)
      ..._page(
        [
          for (final r in page)
            if (!atEdge(r, pages[i].height) || !_isEdging(key(r), edges[key(r)]!, pages.length)) r,
        ],
        i,
        body,
      ),
  ];
}

bool _isEdging(String text, int times, int pages) {
  if (isHeading(text)) return false;
  return (times > 2 && times * 2 >= pages) ||
      RegExp(r'^(page )?#( ?(of|/) ?#)?$', caseSensitive: false).hasMatch(text) ||
      RegExp(r'^(https?|file)://|^#/#/#, #:#', caseSensitive: false).hasMatch(text);
}

/// Words that stand on one line, cut where there's a gap wider than any space.
List<_Row> _rows(List<Word> words) {
  final lines = <List<Word>>[];
  for (final w in [...words]..sort((a, b) => a.base.compareTo(b.base))) {
    final line = lines.reversed
        .take(4)
        .where((l) => (w.base - l.first.base).abs() < .35 * min(w.size, l.first.size))
        .firstOrNull;
    line == null ? lines.add([w]) : line.add(w);
  }
  return [
    for (final line in lines)
      () {
        line.sort((a, b) => a.left.compareTo(b.left));
        final pieces = <List<Word>>[];
        for (final w in line) {
          final before = pieces.lastOrNull?.last;
          if (before == null || w.left - before.right > 1.4 * max(w.size, before.size)) {
            pieces.add([w]);
          } else {
            pieces.last.add(w);
          }
        }
        return [for (final p in pieces) _Piece(p)];
      }(),
  ];
}

List<DocLine> _page(List<_Row> rows, int page, double body) {
  final lines = [for (final column in _columns(rows, body)) ..._whole(_lines(column), page, body)];
  // The dish's name is the biggest thing on the page, even if it's printed beside the rest.
  final named = lines.where((l) => l.isBig && !isHeading(l.text)).toList();
  if (named.isEmpty) return lines;
  final biggest = named.map((l) => l.size).reduce(max);
  final first = lines.indexWhere((l) => l.size == biggest && named.contains(l));
  var last = first;
  while (last + 1 < lines.length &&
      (lines[last + 1].size - biggest).abs() < .08 * biggest &&
      !isHeading(lines[last + 1].text)) {
    last++;
  }
  final name = lines.sublist(first, last + 1);
  // Two names as big are two recipes, and are already in the right places.
  final another = named.any((l) => !name.contains(l) && l.size > .9 * biggest);
  if (another) return lines;
  return [
    DocLine(name.map((l) => l.text).join(' '), size: biggest, page: page),
    ...lines.take(first),
    ...lines.skip(last + 1),
  ];
}

/// Cuts a page into columns, in reading order: what's above them, the left, the right, and
/// what's below.
List<List<_Row>> _columns(List<_Row> rows, double body) {
  if (rows.length < 3) return [if (rows.isNotEmpty) rows];
  var best = (from: 0, to: 0, at: 0.0);
  for (var i = 0; i < rows.length; i++) {
    if (rows.length - i <= best.to - best.from) break;
    for (var j = i; j < rows.length; j++) {
      // A dish's name starts again, whatever the columns around it do.
      if (j > i && rows[j].length == 1 && rows[j].single.size > 1.7 * body) break;
      // So does the page, at a method that's under its ingredients rather than beside them.
      if (j > i && _crosses(rows[j], rows) || _isFacts(rows[j])) break;
      final gaps = _gaps(rows.sublist(i, j + 1), body);
      if (gaps.isEmpty) break;
      if (j - i + 1 <= best.to - best.from) continue;
      final at = _gutter(rows.sublist(i, j + 1), gaps, body);
      if (at != null) best = (from: i, to: j + 1, at: at);
    }
  }
  if (best.to == 0) return [rows];
  List<_Row> side(bool Function(_Piece) on) => [
    for (final r in rows.sublist(best.from, best.to))
      if (r.where(on).toList() case final row when row.isNotEmpty) row,
  ];
  return [
    ..._columns(rows.sublist(0, best.from), body),
    ..._columns(side((p) => p.left < best.at), body),
    ..._columns(side((p) => p.left >= best.at), body),
    ..._columns(rows.sublist(best.to), body),
  ];
}

/// The upright strips with nothing printed in them. While there's only one column so far, what's
/// to the right of it may still turn out to be one.
List<({double from, double to})> _gaps(List<_Row> rows, double body) {
  final pieces = rows.expand((r) => r).toList()..sort((a, b) => a.left.compareTo(b.left));
  final gaps = <({double from, double to})>[];
  var right = pieces.first.right;
  for (final p in pieces.skip(1)) {
    if (p.left - right > 1.2 * body) gaps.add((from: right, to: p.left));
    right = max(right, p.right);
  }
  if (gaps.isEmpty && rows.every((r) => r.length == 1)) {
    gaps.add((from: right, to: double.infinity));
  }
  return gaps;
}

/// The middle of the strip between two columns, if one of them is that, and not the space between
/// an amount and its ingredient.
double? _gutter(List<_Row> rows, List<({double from, double to})> gaps, double body) {
  final found = <({double at, double width})>[];
  for (final gap in gaps.where((g) => g.to.isFinite)) {
    final left = <_Piece>[], right = <_Piece>[];
    for (final p in rows.expand((r) => r)) {
      (p.left < gap.to ? left : right).add(p);
    }
    if (left.length < 2 || right.length < 2) continue;
    // Only what's right beside the gap: an amount further away may be in a table of its own.
    final i = gaps.indexOf(gap);
    final beside = i == 0 ? left : left.where((p) => p.left >= gaps[i - 1].to).toList();
    final last = i + 1 == gaps.length || gaps[i + 1].to.isInfinite;
    bool mostly(List<_Piece> side, bool Function(String) what) =>
        side.where((p) => what(p.text)).length > side.length * .5;
    if (mostly(
          beside,
          (t) => isAmount(t) || _marker.hasMatch(t) || RegExp(r'^\d{1,2}$').hasMatch(t),
        ) ||
        // "Flour ..... 200g", unless what follows the amounts is what they're of.
        last && mostly(right, isAmount)) {
      continue;
    }
    double top(List<_Piece> side) => side.map((p) => p.base).reduce(min);
    double bottom(List<_Piece> side) => side.map((p) => p.base).reduce(max);
    final shared = min(bottom(left), bottom(right)) - max(top(left), top(right));
    if (shared < 1.5 * body) continue;
    found.add((at: (gap.from + gap.to) / 2, width: gap.to - gap.from));
  }
  if (found.isEmpty) return null;
  return found.reduce((a, b) => a.width >= b.width ? a : b).at;
}

/// "Serves 4     Prep 10 minutes     Cook 1 hour", spread across the page.
bool _isFacts(_Row row) => row.length > 1 && row.every((p) => isFact(p.text));

bool _crosses(_Row row, List<_Row> rows) =>
    row.length == 1 &&
    isMethodHeading(row.single.text) &&
    row.single.left < rows.expand((r) => r).map((p) => p.left).reduce(min) + 2 * row.single.size;

class _Line {
  _Line(this.text, this.left, this.right, this.base, this.size, this.firstWord);

  final String text;
  final double left, right, base, size, firstWord;
}

/// One column's lines. An amount or a bullet belongs to what's beside it; other things that are
/// far apart on one line ("Serves 4      Prep 10 min") don't belong together.
List<_Line> _lines(List<_Row> rows) {
  final lines = <_Line>[];
  for (final row in rows) {
    var open = false;
    for (final p in row) {
      final before = open ? lines.removeLast() : null;
      final swap = before == null && p != row.first && isAmount(p.text);
      if (swap && !isAmount(lines.last.text)) {
        // "Flour ........ 200g"
        final name = lines.removeLast();
        final text = '${p.text} ${name.text.replaceFirst(RegExp(r'[\s.…_]+$'), '')}';
        lines.add(_Line(text, name.left, p.right, name.base, name.size, name.firstWord));
        continue;
      }
      final amounts = before != null && isAmount(before.text) && isAmount(p.text);
      lines.add(
        _Line(
          before == null ? p.text : '${before.text}${amounts ? ' / ' : ' '}${p.text}',
          before?.left ?? p.left,
          p.right,
          p.base,
          p.size,
          before?.firstWord ?? p.firstWord,
        ),
      );
      open = _marker.hasMatch(p.text) || isAmount(p.text) || RegExp(r'^\d{1,2}$').hasMatch(p.text);
    }
  }
  return lines;
}

/// Puts wrapped lines back together.
List<DocLine> _whole(List<_Line> lines, int page, double body) {
  if (lines.isEmpty) return const [];
  // Where the text goes up to: less far beside a picture than elsewhere.
  double edge(int i) => lines
      .sublist(max(0, i - 4), min(lines.length, i + 5))
      .where((l) => (l.size - lines[i].size).abs() < .15 * body)
      .map((l) => l.right)
      .reduce(max);
  final gaps = [
    for (var i = 1; i < lines.length; i++)
      if (lines[i].base - lines[i - 1].base case final gap
          when gap > 0 && (lines[i].size - lines[i - 1].size).abs() < .15 * body)
        gap,
  ]..sort();
  // The space between lines of one paragraph: the smaller of the usual ones.
  final leading = gaps.isEmpty ? 0.0 : gaps[gaps.length ~/ 4];
  final result = <DocLine>[];
  var shopping = false;
  for (final (i, line) in lines.indexed) {
    final before = i == 0 ? null : lines[i - 1];
    if (isIngredientsHeading(line.text)) shopping = true;
    if (isMethodHeading(line.text)) shopping = false;
    if (before != null && _continues(before, line, result.last.text, leading, edge(i), shopping)) {
      final so = result.removeLast();
      final joined = so.text.endsWith('-') ? '${so.text}${line.text}' : '${so.text} ${line.text}';
      result.add(DocLine(joined, size: so.size, page: page));
    } else {
      result.add(DocLine(line.text, size: line.size / body, page: page));
    }
  }
  return result;
}

bool _continues(_Line a, _Line b, String soFar, double leading, double edge, bool shopping) {
  if (_startsMarked.hasMatch(b.text) || isHeading(a.text) || isHeading(b.text)) return false;
  if (_numbered.hasMatch(b.text)) return false;
  if (_serves.hasMatch(a.text) || _serves.hasMatch(b.text)) return false;
  if ((a.size - b.size).abs() > .12 * a.size) return false;
  final gap = b.base - a.base;
  if (gap <= 0 || gap > max(leading * 1.3, 2 * a.size)) return false;
  final open = '('.allMatches(soFar).length > ')'.allMatches(soFar).length;
  if (open) return true;
  // If the next word would have fitted, the line ended there on purpose.
  final full = a.right + b.firstWord + .4 * a.size > edge;
  final small = RegExp(r'^[\p{Ll}(]', unicode: true).hasMatch(b.text);
  final hangs = RegExp(r'([,&-]|\b(and|or|with|of|in|into|for|to|about|the|a))$').hasMatch(a.text);
  if (!shopping) return full || hangs || small && !RegExp(r'[.!?:]$').hasMatch(a.text);
  return small && (full || hangs || b.left > a.left + .6 * a.size);
}
