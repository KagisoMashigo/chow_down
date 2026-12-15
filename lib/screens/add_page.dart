import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../import/fetcher.dart';
import '../import/page_reader.dart';
import '../import/text_reader.dart';
import '../recipe/recipe.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import 'browser_page.dart';
import 'edit_page.dart';
import 'recipe_page.dart';

/// [text] is a link or a recipe shared from another app, and is dealt with right away.
Future<void> openAdd(BuildContext context, {String? text}) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AddPage(text: text)));

class AddPage extends StatefulWidget {
  const AddPage({super.key, this.text});

  final String? text;

  @override
  State<AddPage> createState() => _AddPageState();
}

class _AddPageState extends State<AddPage> with WidgetsBindingObserver {
  late final _text = TextEditingController(text: widget.text);
  Uri? _fetching;
  ImportProblem? _problem;
  Uri? _problemUrl;
  bool _linkCopied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.text != null) {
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
      _show(found);
    }
  }

  Future<void> _fetch(Uri url) async {
    final already = context.read<Cookbook>().bySource(url.toString());
    if (already != null) {
      Navigator.pop(context);
      openRecipe(context, already);
      context.say('Recipe already saved');
      return;
    }
    setState(() {
      _fetching = url;
      _problem = null;
    });
    try {
      final found = await fetchRecipe(url);
      if (!mounted || _fetching != url) return;
      HapticFeedback.mediumImpact();
      _show(found);
    } on ImportException catch (e) {
      if (!mounted || _fetching != url) return;
      setState(() {
        _fetching = null;
        _problem = e.problem;
        _problemUrl = url;
      });
    }
  }

  void _show(FoundRecipe found) => Navigator.pushReplacement(
    context,
    MaterialPageRoute<void>(
      builder: (_) => RecipePage(found: found.toRecipe(newId(), DateTime.now())),
    ),
  );

  Future<void> _browse(Uri url) async {
    final found = await Navigator.push<FoundRecipe>(
      context,
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => BrowserPage(url: url)),
    );
    if (found != null && mounted) _show(found);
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
        body: _fetching != null
            ? _Fetching(_fetching!, onStop: () => setState(() => _fetching = null))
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

class _Way extends StatelessWidget {
  const _Way(this.icon, this.label, this.onTap);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0x40FFFFFF))),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white),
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

class _Fetching extends StatelessWidget {
  const _Fetching(this.url, {required this.onStop});

  final Uri url;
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
            'from ${url.host.replaceFirst('www.', '')}',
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
