/// Finds the recipes in a file: a PDF, a Word document, plain text or a saved web page. It's all
/// done on the phone, and the file isn't kept.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx_engine/pdfrx_engine.dart';
import 'package:xml/xml.dart';

import 'import_problem.dart';
import 'page_layout.dart';
import 'page_reader.dart';
import 'text_reader.dart';

const documentLimit = 60 * 1024 * 1024;

/// More pages than any cookbook worth reading on a phone.
const _pageLimit = 500;

bool isPdf(List<int> bytes) => latin1.decode(bytes.take(1024).toList()).contains('%PDF-');

/// The recipes in a file. What kind of file it is shows in its [bytes], whatever its [name] says.
/// Throws an [ImportException] if there are none.
Future<List<FoundRecipe>> readDocument(Uint8List bytes, {String name = ''}) async {
  if (bytes.isEmpty || bytes.length > documentLimit) throw _bad;
  // Only what comes before the last dot, and not "doc_3F2A" or the like.
  final title = p.basenameWithoutExtension(name).replaceAll(RegExp(r'[_\s]+'), ' ').trim();
  if (isPdf(bytes)) return _readPdf(bytes, title);
  final found = await Isolate.run(() {
    if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) return _readWord(bytes, title);
    final text = _decode(bytes);
    if (text == null || text.startsWith(r'{\rtf')) throw _bad;
    if (RegExp(r'^\s*<(!doctype html|html|\?xml)', caseSensitive: false).hasMatch(text)) {
      final page = readPage(text, Uri.parse('https://saved.invalid/'));
      return page == null ? const <FoundRecipe>[] : [page.fromFile()];
    }
    return _recipes([for (final line in text.split(RegExp(r'\r\n?|\n|\f'))) DocLine(line)], title);
  });
  if (found.isEmpty) throw const ImportException(ImportProblem.noRecipeInFile);
  return found;
}

const _bad = ImportException(ImportProblem.badFile);

/// Null if it isn't text at all.
String? _decode(Uint8List bytes) {
  if (bytes.length > 1 &&
      (bytes[0] == 0xFF && bytes[1] == 0xFE || bytes[0] == 0xFE && bytes[1] == 0xFF)) {
    final little = bytes[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
    ]);
  }
  if (bytes.take(8192).contains(0)) return null;
  try {
    return utf8.decode(bytes).replaceFirst('\uFEFF', '');
  } on FormatException {
    return latin1.decode(bytes);
  }
}

// --- Finding the recipes ---------------------------------------------------

/// Where each recipe starts: at its name, the last big line before its ingredients.
List<int> _starts(List<DocLine> lines) {
  // Each recipe has one of these, whichever the writer uses more.
  List<int> all(bool Function(String) heading) => [
    for (final (i, l) in lines.indexed)
      if (heading(l.text)) i,
  ];
  final ingredients = all(isIngredientsHeading), methods = all(isMethodHeading);
  final byMethod = methods.length > ingredients.length * 1.5;
  final marks = <(int, int)>[]; // Each heading, and the first line that could be its recipe's.
  for (final i in byMethod ? methods : ingredients) {
    final before = marks.isEmpty ? -1 : marks.last.$1;
    final method = methods.where((m) => m > before && m < i).lastOrNull;
    // "Ingredients" again, with no method in between, is the same recipe.
    if (!byMethod && marks.isNotEmpty && method == null) continue;
    marks.add((i, max(before, byMethod ? before : method ?? before) + 1));
  }
  List<int> names((int, int) mark) => [
    for (var j = mark.$2; j < mark.$1; j++)
      if (lines[j].isBig && !isHeading(lines[j].text)) j,
  ];
  // In a book they're all set alike. What's bigger is the chapter.
  final sizes = [
    for (final m in marks)
      if (names(m) case final n when n.isNotEmpty) n.map((j) => lines[j].size).reduce(max),
  ]..sort();
  final usual = sizes.isEmpty ? 0.0 : sizes[sizes.length ~/ 2];
  return [
    for (final m in marks)
      () {
        final big = names(m);
        final alike = big.where((j) => (lines[j].size - usual).abs() < .12 * usual);
        if (marks.length > 3 && alike.isNotEmpty) return alike.last;
        if (big.isNotEmpty) return big.reduce((a, b) => lines[a].size >= lines[b].size ? a : b);
        // Nothing stands out, so it's from the top of the page.
        return max(m.$2, lines.indexWhere((l) => l.page == lines[m.$1].page));
      }(),
  ];
}

List<FoundRecipe> _recipes(
  List<DocLine> lines,
  String name, {
  Uint8List? Function(int from, int to)? photo,
}) {
  final text = [
    for (final l in lines)
      if (l.text.trim().isNotEmpty) l,
  ];
  final starts = _starts(text);
  if (starts.length < 2) {
    // One recipe has the whole document, unless there's a cover or an introduction before it.
    starts
      ..clear()
      ..add(0);
  }
  final found = <FoundRecipe>[];
  for (final (i, start) in starts.indexed) {
    final end = i + 1 < starts.length ? starts[i + 1] : text.length;
    final own = text.sublist(start, end);
    if (own.isEmpty) continue;
    // Its first line is its name, unless it goes straight to the ingredients.
    final untitled = isHeading(own.first.text);
    final recipe = readText(
      [
        for (final (i, l) in own.indexed)
          i > 0 && _isSubheading(l, own.elementAtOrNull(i + 1)) ? '${l.text.trim()}:' : l.text,
      ].join('\n'),
      title: untitled && name.isNotEmpty ? name : null,
    );
    if (recipe == null) continue;
    // Half a recipe is worth having alone, but among others it's a tip or a contents page.
    if (starts.length > 1 && (recipe.ingredients.isEmpty || recipe.method.isEmpty)) continue;
    found.add(recipe.fromFile(photo: photo?.call(own.first.page, own.last.page)));
  }
  return found;
}

/// "For the sauce", set bigger than what follows. It gets the colon it has in pasted text.
bool _isSubheading(DocLine line, DocLine? next) {
  final text = line.text.trim();
  return line.size > 1.12 &&
      next != null &&
      next.size < line.size * .95 &&
      text.length < 50 &&
      RegExp(r'^\p{Lu}.{3,}[^\d:.,!?]$', unicode: true).hasMatch(text) &&
      !isHeading(text) &&
      !RegExp(r'^(serves|makes|yield|prep|cook|total)\b', caseSensitive: false).hasMatch(text);
}

// --- Word ------------------------------------------------------------------

List<FoundRecipe> _readWord(Uint8List bytes, String name) {
  final Archive zip;
  final XmlDocument document;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
    document = _xml(zip, 'word/document.xml')!;
  } catch (_) {
    throw _bad;
  }
  final numbered = _numberedLists(zip);
  final lines = <DocLine>[];
  var page = 0;

  List<DocLine> paragraph(XmlElement para) {
    final properties = para.getElement('w:pPr');
    final style = properties?.getElement('w:pStyle')?.getAttribute('w:val')?.toLowerCase() ?? '';
    final list = properties?.getElement('w:numPr')?.getElement('w:numId')?.getAttribute('w:val');
    final text = StringBuffer();
    var size = 0.0;
    void read(XmlElement e) {
      switch (e.name.qualified) {
        case 'w:t':
          text.write(e.innerText);
        case 'w:tab':
          text.write(' ');
        case 'w:br' || 'w:cr':
          if (e.getAttribute('w:type') == 'page') page++;
          text.write('\n');
        case 'w:sz':
          size = max(size, (double.tryParse(e.getAttribute('w:val') ?? '') ?? 0) / 2);
        // Deleted words, and text boxes written a second time for old versions of Word.
        case 'w:del' || 'mc:Fallback' || 'w:pPr' || 'w:instrText':
          break;
        default:
          e.childElements.forEach(read);
      }
    }

    read(para);
    final big = style.contains('title')
        ? 3.0
        : RegExp(r'heading\s*1').hasMatch(style)
        ? 2.0
        : style.contains('heading')
        ? 1.25
        : size / 11;
    return [
      for (final part in text.toString().split('\n'))
        if (_clean(part) case final t when t.isNotEmpty)
          DocLine(
            list == null || list == '0'
                ? t
                : numbered.contains(list)
                ? '1. $t'
                : '• $t',
            size: max(1, big),
            page: page,
          ),
    ];
  }

  void read(XmlElement e) {
    switch (e.name.qualified) {
      case 'w:p':
        lines.addAll(paragraph(e));
      case 'w:tr':
        final cells = [
          for (final cell in e.findElements('w:tc'))
            [for (final para in cell.findAllElements('w:p')) ...paragraph(para)],
        ].where((c) => c.isNotEmpty).toList();
        // "200g | flour" is one ingredient. Cells with more in them are columns.
        if (cells.length > 1 && cells.every((c) => c.length == 1)) {
          lines.add(DocLine(cells.map((c) => c.single.text).join(' '), page: page));
        } else {
          cells.forEach(lines.addAll);
        }
      default:
        e.childElements.forEach(read);
    }
  }

  read(document.rootElement);
  final photo = _wordPhoto(zip);
  final found = _recipes(lines, name);
  // With several recipes there's no telling whose it is.
  return found.length == 1 ? [found.single.fromFile(photo: photo)] : found;
}

XmlDocument? _xml(Archive zip, String path) {
  final file = zip.findFile(path);
  if (file == null || file.size > 40 * 1024 * 1024) return null;
  return XmlDocument.parse(utf8.decode(file.content));
}

/// Which lists count, rather than have bullets.
Set<String> _numberedLists(Archive zip) {
  try {
    final root = _xml(zip, 'word/numbering.xml')!.rootElement;
    final counting = {
      for (final a in root.findElements('w:abstractNum'))
        if (a.getElement('w:lvl')?.getElement('w:numFmt')?.getAttribute('w:val') != 'bullet')
          a.getAttribute('w:abstractNumId'),
    };
    return {
      for (final n in root.findElements('w:num'))
        if (counting.contains(n.getElement('w:abstractNumId')?.getAttribute('w:val')))
          ?n.getAttribute('w:numId'),
    };
  } catch (_) {
    return const {};
  }
}

Uint8List? _wordPhoto(Archive zip) {
  final pictures = [
    for (final f in zip.files)
      if (RegExp(r'^word/media/.*\.(jpe?g|png)$', caseSensitive: false).hasMatch(f.name) &&
          f.size < 30 * 1024 * 1024)
        f,
  ]..sort((a, b) => b.size.compareTo(a.size));
  for (final f in pictures.take(3)) {
    try {
      final picture = img.decodeImage(f.content);
      if (picture != null && _isDish(picture.width, picture.height)) return _jpeg(picture);
    } catch (_) {
      // Another may do.
    }
  }
  return null;
}

// --- PDF -------------------------------------------------------------------

Future<List<FoundRecipe>> _readPdf(Uint8List bytes, String name) async {
  await pdfrxInitialize(tmpPath: Directory.systemTemp.path);
  final PdfDocument document;
  try {
    document = await PdfDocument.openData(bytes);
  } on PdfPasswordException {
    throw const ImportException(ImportProblem.lockedFile);
  } catch (_) {
    throw _bad;
  }
  try {
    final pages = document.pages.take(_pageLimit).toList();
    final words = [
      for (final page in pages)
        (height: page.height, words: pdfWords(await page.loadText(), page.height)),
    ];
    if (words.every((w) => w.words.length < 5)) {
      throw const ImportException(ImportProblem.picturesOnly);
    }
    final spans = <(int, int)>[];
    final found = await Isolate.run(() {
      final spans = <(int, int)>[];
      final found = _recipes(
        readLayout(words),
        name,
        photo: (from, to) {
          spans.add((from, to));
          return null;
        },
      );
      return (found, spans);
    });
    spans.addAll(found.$2);
    if (found.$1.isEmpty) throw const ImportException(ImportProblem.noRecipeInFile);
    return [
      for (final (i, recipe) in found.$1.indexed)
        recipe.fromFile(photo: await _pdfPhoto(pages.sublist(spans[i].$1, spans[i].$2 + 1))),
    ];
  } finally {
    await document.dispose();
  }
}

/// The words on a page, from where each letter is.
List<Word> pdfWords(PdfPageRawText? text, double height) {
  if (text == null) return const [];
  final words = <Word>[];
  var letters = <(String, PdfRect)>[];
  void close() {
    if (letters.isEmpty) return;
    final word = _clean(letters.map((l) => l.$1).join());
    final sizes = [
      for (final (c, r) in letters)
        if (r.height > 0)
          if (_tall.hasMatch(c)) r.height else if (_short.hasMatch(c)) r.height * 1.4,
    ]..sort();
    final standing = [
      for (final (c, r) in letters)
        if (!_hanging.hasMatch(c)) r.bottom,
    ];
    final bottom = standing.isEmpty
        ? letters.map((l) => l.$2.bottom).reduce(min)
        : standing.reduce(min);
    final tallest = letters.map((l) => l.$2.height).reduce(max);
    if (word.isNotEmpty && tallest > 0) {
      words.add(
        Word(
          word,
          letters.map((l) => l.$2.left).reduce(min),
          letters.map((l) => l.$2.right).reduce(max),
          height - bottom,
          // Marks and bullets say little about the size of the letters by them.
          sizes.isEmpty ? (words.lastOrNull?.size ?? tallest) : sizes[sizes.length ~/ 2],
        ),
      );
    }
    letters = [];
  }

  for (var i = 0; i < text.fullText.length && i < text.charRects.length; i++) {
    final c = text.fullText[i];
    final r = text.charRects[i];
    if (c.trim().isEmpty) {
      // "fi ve": a gap that isn't there, after two letters printed as one.
      final next = i + 1 < text.charRects.length ? text.charRects[i + 1] : null;
      final last = letters.lastOrNull?.$2;
      final none =
          c == ' ' &&
          next != null &&
          last != null &&
          next.height > 0 &&
          next.left >= last.left &&
          next.left - last.right < .1 * max(last.height, next.height);
      if (!none) close();
      continue;
    }
    if (letters.isNotEmpty) {
      final last = letters.last.$2;
      final line = max(last.height, r.height);
      // Some files have no spaces or line ends, only gaps. "11" has a wide one of its own.
      final digits = RegExp(r'\d\d').hasMatch('${letters.last.$1}$c');
      if (r.left - last.right > (digits ? 1 : .32) * line ||
          r.left < letters.first.$2.left - line ||
          r.top < last.bottom ||
          r.bottom > last.top) {
        close();
      }
    }
    letters.add((c, r));
  }
  close();
  return words;
}

final _tall = RegExp('[A-Z0-9bdfhkl]');
final _short = RegExp('[aceimnorsuvwxz]');
final _hanging = RegExp(r'''[gjpqyQ,;()\[\]•·'"’‘“”*°–—-]''');

/// The biggest picture on a recipe's pages that could be of a dish: not a logo, a strip of
/// decoration, or the paper the page is printed on.
Future<Uint8List?> _pdfPhoto(List<PdfPage> pages) async {
  try {
    final pictures = <(PdfPageImageObject, double)>[];
    for (final page in pages) {
      for (final i in await page.loadImages()) {
        final part = i.bounds.width * i.bounds.height / (page.width * page.height);
        if (part > .03 && part < .9 && _isDish(i.width, i.height)) pictures.add((i, part));
      }
    }
    if (pictures.isEmpty) return null;
    final raw = await pictures.reduce((a, b) => a.$2 >= b.$2 ? a : b).$1.loadImage();
    if (raw == null) return null;
    final (pixels, width, height) = (raw.pixels, raw.width, raw.height);
    final jpeg = await Isolate.run(
      () => _jpeg(
        img.Image.fromBytes(
          width: width,
          height: height,
          bytes: pixels.buffer,
          bytesOffset: pixels.offsetInBytes,
          numChannels: 4,
          order: img.ChannelOrder.bgra,
        ),
      ),
    );
    raw.dispose();
    return jpeg;
  } catch (_) {
    return null; // The recipe matters more than its picture.
  }
}

bool _isDish(int width, int height) =>
    min(width, height) >= 240 && width < height * 2.6 && height < width * 2;

Uint8List _jpeg(img.Image picture) {
  final small = max(picture.width, picture.height) <= 1800
      ? picture
      : img.copyResize(
          picture,
          width: picture.width >= picture.height ? 1800 : null,
          height: picture.width >= picture.height ? null : 1800,
          interpolation: img.Interpolation.average,
        );
  return img.encodeJpg(small, quality: 86);
}

const _joined = {
  'ﬀ': 'ff', 'ﬁ': 'fi', 'ﬂ': 'fl', 'ﬃ': 'ffi', 'ﬄ': 'ffl', '⁄': '/', '\u00AD': '',
  // How the PDF reader writes a hyphen at the end of a line.
  '\u0002': '-', '\uFFFE': '-', //
};

/// Letters a printer joins up, and bullets from a font of symbols, as ordinary ones.
String _clean(String text) => text
    .replaceAllMapped(RegExp('[ﬀﬁﬂﬃﬄ⁄\u00AD\u0002\uFFFE]'), (m) => _joined[m[0]]!)
    .replaceAll(RegExp('[\uE000-\uF8FF]'), '•')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
