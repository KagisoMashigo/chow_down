import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'page_reader.dart';

enum ImportProblem {
  notALink('Link not valid'),
  offline('Can’t reach the site. Check your connection.'),
  missing('Page not found'),
  refused('This site blocks apps. Open the page to save the recipe.'),
  noRecipe('No recipe found on this page');

  const ImportProblem(this.message);
  final String message;

  /// Whether opening the page in the app's browser could still work.
  bool get canBrowse => this == refused || this == noRecipe;
}

class ImportException implements Exception {
  const ImportException(this.problem);
  final ImportProblem problem;

  @override
  String toString() => problem.message;
}

/// The first link in some text: apps often share "Look at this! https://…".
Uri? findLink(String text) {
  final found =
      RegExp(r'https?://[^\s<>"]+', caseSensitive: false).firstMatch(text)?[0] ??
      RegExp(
        r'^(?:www\.)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:/\S*)?$',
        caseSensitive: false,
      ).firstMatch(text.trim())?[0];
  if (found == null) return null;
  final trimmed = found.replaceFirst(RegExp(r'[).,!?]+$'), '');
  final uri = Uri.tryParse(trimmed.contains('://') ? trimmed : 'https://$trimmed');
  if (uri == null || !uri.host.contains('.')) return null;
  // Phones block plain http.
  return uri.scheme.toLowerCase() == 'http' ? uri.replace(scheme: 'https') : uri;
}

const _limit = 12 * 1024 * 1024;

/// Reads the recipe at a link, straight from the site to this phone. It says who it is, and
/// takes no for an answer: where a site turns apps away, the person can open the page.
Future<FoundRecipe> fetchRecipe(Uri url, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final request = http.Request('GET', url)
      ..headers['User-Agent'] = 'ChowDown/2.0 (personal recipe app)'
      ..headers['Accept'] = 'text/html,application/xhtml+xml'
      ..headers['Accept-Language'] = 'en';
    final response = await c.send(request).timeout(const Duration(seconds: 20));
    switch (response.statusCode) {
      case 200:
        break;
      case 404 || 410:
        throw const ImportException(ImportProblem.missing);
      case 401 || 402 || 403 || 406 || 429 || 451 || 503:
        throw const ImportException(ImportProblem.refused);
      default:
        throw const ImportException(ImportProblem.offline);
    }
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(const Duration(seconds: 20))) {
      bytes.addAll(chunk);
      if (bytes.length > _limit) break;
    }
    final found = readPage(_decode(bytes, response.headers['content-type']), url);
    if (found == null) throw const ImportException(ImportProblem.noRecipe);
    return found;
  } on TimeoutException {
    throw const ImportException(ImportProblem.offline);
  } on SocketException {
    throw const ImportException(ImportProblem.offline);
  } on HandshakeException {
    throw const ImportException(ImportProblem.offline);
  } on http.ClientException {
    throw const ImportException(ImportProblem.offline);
  } finally {
    if (client == null) c.close();
  }
}

String _decode(List<int> bytes, String? contentType) {
  final header = RegExp(
    r'charset=([\w-]+)',
    caseSensitive: false,
  ).firstMatch(contentType ?? '')?[1];
  final head = latin1.decode(bytes.take(2048).toList());
  final charset =
      (header ??
              RegExp(r'charset=["\x27]?([\w-]+)', caseSensitive: false).firstMatch(head)?[1] ??
              'utf-8')
          .toLowerCase();
  return charset.startsWith('iso-8859') || charset == 'windows-1252'
      ? latin1.decode(bytes)
      : utf8.decode(bytes, allowMalformed: true);
}
