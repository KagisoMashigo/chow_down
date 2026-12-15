import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../import/document_reader.dart';
import '../import/fetcher.dart';
import '../import/page_reader.dart';
import '../import/text_reader.dart';
import '../recipe/recipe.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import 'browser_page.dart';
import 'edit_page.dart';
import 'recipe_page.dart';

/// A copy of a file, made for this app to read.
typedef SharedFile = ({String path, String name});

/// [text] is a link or a recipe shared from another app, and [file] a document. Either is dealt
/// with right away.
Future<void> openAdd(BuildContext context, {String? text, SharedFile? file}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AddPage(text: text, file: file),
      ),
    );

class AddPage extends StatefulWidget {
  const AddPage({super.key, this.text, this.file});

  final String? text;
  final SharedFile? file;

  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> with WidgetsBindingObserver {
  late final _text = TextEditingController(text: widget.text);

  /// The site or file being read, while it is.
  String? _reading;
  int _request = 0;
  ImportProblem? _problem;
  Uri? _problemUrl;
  bool _linkCopied = false;

  /// The recipes of a file that has more than one, to choose from.
  List<(Recipe, Uint8List?)>? _several;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.file case final file?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _read(file.name, () async {
          final copy = File(file.path);
          final bytes = await copy.readAsBytes();
          unawaited(copy.delete().then<void>((_) {}, onError: (_) {}));
          return readDocument(bytes, name: file.name);
        });
      });
    } else if (widget.text != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    } else {
      _lookForLink();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _lookForLink();
  }

  /// Whether there's a link waiting to be pasted. What it is isn't looked at until asked.
  Future<void> _lookForLink() async {
    try {
      final has = await const MethodChannel('chow_down/platform')
          .invokeMethod<bool>('clipboardHasLink');
      if (mounted) setState(() => _linkCopied = has ?? false);
    } on MissingPluginException {
      // Only on a phone.
    }
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      context.say('Nothing to paste');
      return;
    }
    _text.text = text;
    _go();
  }

  void _go() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    final url = findLink(text);
    // Several lines around a link are the recipe itself, with a link in it.
    if (url != null && text.split('\n').where((l) => l.trim().isNotEmpty).length < 6) {
      _fetch(url);
      return;
    }
    final found = readText(text);
    if (found == null) {
      setState(() => _problem = ImportProblem.notALink);
    } else {
      _show([found]);
    }
  }

  Future<void> _fetch(Uri url) async {
    // A PDF may have other recipes in it.
    final already = url.path.toLowerCase().endsWith('.pdf')
        ? null
        : context.read<Cookbook>().bySource(url.toString());
    if (already != null) {
      Navigator.pop(context);
      openRecipe(context, already);
      context.say('Recipe already saved');
      return;
    }
    _problemUrl = url;
    await _read(url.host.replaceFirst('www.', ''), () => fetchRecipes(url));
  }

  Future<void> _chooseFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Documents',
          extensions: ['pdf', 'docx', 'txt', 'md', 'html', 'htm'],
          mimeTypes: [
            'application/pdf',
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'text/*',
          ],
          uniformTypeIdentifiers: [
            'com.adobe.pdf',
            'org.openxmlformats.wordprocessingml.document',
            'public.text',
          ],
        ),
      ],
    );
    if (file == null || !mounted) return;
    await _read(file.name, () async {
      if (await file.length() > documentLimit) throw const ImportException(ImportProblem.badFile);
      return readDocument(await file.readAsBytes(), name: file.name);
    });
  }

  /// Shows what [find] finds, or why it couldn't. [from] is where it's looking.
  Future<void> _read(String from, Future<List<FoundRecipe>> Function() find) async {
    final request = ++_request;
    setState(() {
      _reading = from;
      _problem = null;
    });
    ImportProblem problem;
    try {
      final found = await find();
      if (!mounted || _request != request) return;
      HapticFeedback.mediumImpact();
      _show(found);
      return;
    } on ImportException catch (e) {
      problem = e.problem;
    } catch (_) {
      problem = ImportProblem.badFile;
    }
    if (!mounted || _request != request) return;
    setState(() {
      _reading = null;
      _problem = problem;
    });
  }

  void _cancel() => setState(() {
    _request++;
    _reading = null;
  });

  void _show(List<FoundRecipe> found) {
    final now = DateTime.now();
    final recipes = [for (final f in found) (f.toRecipe(newId(), now), f.photo)];
    if (recipes.length > 1) {
      setState(() {
        _reading = null;
        _several = recipes;
      });
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RecipePage(found: recipes.single.$1, photo: recipes.single.$2),
      ),
    );
  }

  Future<void> _browse(Uri url) async {
    final found = await Navigator.push<FoundRecipe>(
      context,
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => BrowserPage(url: url)),
    );
    if (found != null && mounted) _show([found]);
  }

  void _write() {
    final now = DateTime.now();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EditPage(
          recipe: Recipe(id: newId(), title: '', addedAt: now, updatedAt: now),
          isNew: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(color: Colors.white, fontSize: 17, height: 1.4);
    return Theme(
      data: look(Brightness.light),
      child: Scaffold(
        backgroundColor: Accent.raspberry.color,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          systemOverlayStyle: overlayOn(Accent.raspberry),
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: _reading != null
            ? _Reading(_reading!, onStop: _cancel)
            : _several != null
            ? _Several(_several!)
            : ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                children: [
                  Text(
                    'Add a recipe',
                    style: display(42, weight: FontWeight.w800, color: Colors.white, height: 1),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Paste a link, or a whole recipe from a message or a caption.',
                    style: white,
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 7,
                    keyboardType: TextInputType.multiline,
                    autocorrect: false,
                    onChanged: (_) => setState(() => _problem = null),
                    decoration: InputDecoration(
                      fillColor: Colors.white,
                      hintText: 'https://…',
                      suffixIcon: _text.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() {
                                _text.clear();
                                _problem = null;
                              }),
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: _text.text.trim().isEmpty ? _paste : _go,
                    child: Text(
                      _text.text.trim().isNotEmpty
                          ? 'Find recipe'
                          : _linkCopied
                          ? 'Paste link'
                          : 'Paste',
                    ),
                  ),
                  if (_problem != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(color: Colors.white, borderRadius: corners),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              _problem == ImportProblem.notALink
                                  ? 'No link or recipe found. Put each ingredient and step on a new line.'
                                  : _problem!.message,
                              style: const TextStyle(fontSize: 16, height: 1.4, color: ink),
                            ),
                          ),
                          if (_problem!.canBrowse) ...[
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _browse(_problemUrl!),
                              child: const Text('Open page'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  _Way(Icons.description_outlined, 'Choose a PDF or document', _chooseFile),
                  _Way(
                    Icons.public,
                    'Search the web',
                    () => _browse(Uri.https('duckduckgo.com', '/', {'q': 'recipe'})),
                  ),
                  _Way(Icons.edit_outlined, 'Write a recipe', _write),
                ],
              ),
      ),
    );
  }
}

/// The recipes of a book, to look at and save one by one.
class _Several extends StatelessWidget {
  const _Several(this.recipes);

  final List<(Recipe, Uint8List?)> recipes;

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Cookbook>();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      itemCount: recipes.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Text(
              '${recipes.length} recipes found',
              style: display(34, weight: FontWeight.w800, color: Colors.white, height: 1.05),
            ),
          );
        }
        final (recipe, photo) = recipes[i - 1];
        final saved = book.byId(recipe.id) != null;
        return _Way(
          saved ? Icons.check : Icons.restaurant_menu,
          recipe.title,
          () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => RecipePage(found: recipe, photo: photo),
            ),
          ),
          done: saved,
        );
      },
    );
  }
}

class _Way extends StatelessWidget {
  const _Way(this.icon, this.label, this.onTap, {this.done = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Already saved, which the tick shows and a screen reader says.
  final bool done;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x40FFFFFF))),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, semanticLabel: done ? 'Saved' : null),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              label,
              style: display(19, weight: FontWeight.w600, color: Colors.white),
            ),
          ),
          const Icon(Icons.arrow_forward, color: Colors.white, size: 20),
        ],
      ),
    ),
  );
}

class _Reading extends StatelessWidget {
  const _Reading(this.from, {required this.onStop});

  final String from;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 80),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ChompingLogo(size: 132),
          const SizedBox(height: 40),
          Semantics(
            liveRegion: true,
            child: Text('Finding recipe', style: display(27, color: Colors.white)),
          ),
          const SizedBox(height: 6),
          Text(
            'from $from',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 17),
          ),
          const SizedBox(height: 18),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: onStop,
            child: const Text('Cancel'),
          ),
        ],
      ),
    ),
  );
}
