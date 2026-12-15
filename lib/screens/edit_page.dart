import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../recipe/recipe.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import 'recipe_page.dart';

/// Writing a recipe or changing one. Ingredients and steps are plain text, one to a line,
/// because that's quicker than any form.
class EditPage extends StatefulWidget {
  const EditPage({super.key, required this.recipe, this.isNew = false});

  final Recipe recipe;
  final bool isNew;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  Recipe get _was => widget.recipe;
  late final _title = TextEditingController(text: _was.title);
  late final _serves = TextEditingController(text: '${_was.servings ?? ''}');
  late final _minutes = TextEditingController(text: '${_was.minutes ?? ''}');
  late final _ingredients = TextEditingController(text: sectionsToText(_was.ingredients));
  late final _method = TextEditingController(text: sectionsToText(_was.method));
  late final _tags = TextEditingController(text: _was.tags.join(', '));
  late final _all = [_title, _serves, _minutes, _ingredients, _method, _tags];
  late final _before = [for (final c in _all) c.text];
  XFile? _photo;
  bool _titleMissing = false;

  bool get _changed =>
      _photo != null || [for (final c in _all) c.text].join('\u0000') != _before.join('\u0000');

  @override
  void initState() {
    super.initState();
    _before; // Remembered before anything is typed.
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              minTileHeight: 58,
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              minTileHeight: 58,
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final photo = await ImagePicker().pickImage(source: source, maxWidth: 1800, imageQuality: 86);
      if (photo != null && mounted) setState(() => _photo = photo);
    } catch (_) {
      if (mounted) {
        context.say(
          'No access to your ${source == ImageSource.camera ? 'camera' : 'photos'}. Allow access in your phone’s settings.',
        );
      }
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _titleMissing = true);
      return;
    }
    final minutes = int.tryParse(_minutes.text.trim());
    final serves = int.tryParse(_serves.text.trim());
    final book = context.read<Cookbook>();
    // Taken as it is now: it may have been synced while this was open.
    final now = book.byId(_was.id) ?? _was;
    final saved = now.copyWith(
      title: title,
      servings: () => serves == null || serves < 1 ? null : serves,
      prepMinutes: minutes == _was.minutes ? null : () => null,
      cookMinutes: minutes == _was.minutes ? null : () => null,
      totalMinutes: minutes == _was.minutes ? null : () => minutes == 0 ? null : minutes,
      ingredients: sectionsFromText(_ingredients.text),
      method: sectionsFromText(_method.text),
      tags: {
        for (final t in _tags.text.toLowerCase().split(','))
          if (t.trim().isNotEmpty) t.trim(),
      }.toList(),
    );
    await book.save(saved);
    if (_photo != null) await book.setPhoto(saved.id, await _photo!.readAsBytes());
    if (!mounted) return;
    if (widget.isNew) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => RecipePage(id: saved.id)),
      );
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
      String label,
      TextEditingController c, {
      String? hint,
      String? help,
      int min = 1,
      int? max = 1,
      TextInputType? type,
      String? error,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.texts.titleLarge),
          if (help != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                help,
                style: TextStyle(color: context.faint, fontSize: 14.5, height: 1.35),
              ),
            ),
          const SizedBox(height: 9),
          TextField(
            controller: c,
            minLines: min,
            maxLines: max,
            keyboardType: type,
            textCapitalization: c == _tags ? TextCapitalization.none : TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17, height: 1.5),
            onChanged: (_) => setState(() => _titleMissing = false),
            decoration: InputDecoration(hintText: hint, errorText: error),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        final leave = await confirm(
          context,
          title: 'Discard changes?',
          yes: 'Discard',
          no: 'Keep editing',
        );
        if (leave && context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.maybePop(context),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(80, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: _save,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
          children: [
            Semantics(
              button: true,
              label: 'Change photo',
              child: GestureDetector(
                onTap: _pickPhoto,
                child: ClipRRect(
                  borderRadius: corners,
                  child: SizedBox(
                    height: 176,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _photo != null
                            ? Image.file(File(_photo!.path), fit: BoxFit.cover)
                            : ListenableBuilder(
                                listenable: _title,
                                builder: (context, _) => DishPhoto.of(
                                  context,
                                  _was.copyWith(title: _title.text.isEmpty ? 'Chow' : _title.text),
                                ),
                              ),
                        const Align(
                          alignment: Alignment.bottomRight,
                          child: ColoredBox(
                            color: Colors.black,
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(Icons.photo_camera_outlined, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            field(
              'Name',
              _title,
              hint: 'Beef stew',
              max: 3,
              type: TextInputType.text,
              error: _titleMissing ? 'Enter a name' : null,
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: field('Serves', _serves, hint: '4', type: TextInputType.number),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: field('Minutes', _minutes, hint: '45', type: TextInputType.number),
                ),
              ],
            ),
            field(
              'Ingredients',
              _ingredients,
              help: 'One per line. End a line with a colon for a heading.',
              hint: '2 onions\n500g beef\n\nFor the top:\n4 potatoes',
              min: 6,
              max: null,
              type: TextInputType.multiline,
            ),
            field(
              'Method',
              _method,
              help: 'One step per line. Times like “20 minutes” become timers.',
              hint: 'Fry the onions for 5 minutes.\nAdd the beef.',
              min: 6,
              max: null,
              type: TextInputType.multiline,
            ),
            field('Tags', _tags, help: 'Separate with commas', hint: 'dinner, quick'),
          ],
        ),
      ),
    );
  }
}
