import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../import/meal_db.dart';
import '../recipe/recipe.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import 'recipe_page.dart';

/// Ideas from TheMealDB, for when the cookbook doesn't have the answer.
class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  final _search = TextEditingController();
  late String _choice = pick(places);
  String _asked = '';
  List<Dish>? _dishes;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load(tries: 3);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// [tries] is for the first choice, which was nobody's: if it's empty, another is.
  Future<void> _load({int tries = 0}) async {
    final request = ++_request;
    final db = context.read<MealDb>();
    setState(() {
      _dishes = null;
      _failed = false;
    });
    try {
      final dishes = await (_asked.isNotEmpty
          ? db.search(_asked)
          : kinds.contains(_choice)
          ? db.byKind(_choice)
          : db.byPlace(_choice));
      if (!mounted || request != _request) return;
      if (dishes.isEmpty && tries > 0) {
        _choice = pick(places.where((p) => p != _choice).toList());
        return await _load(tries: tries - 1);
      }
      setState(() => _dishes = dishes);
    } catch (_) {
      if (mounted && request == _request) setState(() => _failed = true);
    }
  }

  void _choose(String choice) {
    tap();
    _search.clear();
    _asked = '';
    _choice = choice;
    _load();
  }

  void _submit(String words) {
    if (words.trim().isEmpty) return;
    _asked = words.trim();
    _load();
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    slivers: [
      const AccentBar('Discover', Accent.cone),
      SliverToBoxAdapter(
        child: ColoredBox(
          color: Accent.cone.color,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _submit,
                  style: const TextStyle(color: ink, fontSize: 17),
                  cursorColor: ink,
                  decoration: const InputDecoration(
                    fillColor: Colors.white,
                    hintText: 'Search dishes',
                    hintStyle: TextStyle(color: Color(0xFF62625E)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: corners,
                      borderSide: BorderSide(width: 2, color: ink),
                    ),
                    prefixIcon: Icon(Icons.search, color: ink),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _open(null),
                  child: const Text('Surprise me'),
                ),
              ],
            ),
          ),
        ),
      ),
      for (final row in [places, kinds])
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(20, row == places ? 14 : 0, 12, 8),
            child: Row(
              children: [
                // The one that's chosen comes first, so it's in sight.
                for (final c in [
                  if (row.contains(_choice)) _choice,
                  ...row.where((c) => c != _choice),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(c),
                      selected: _asked.isEmpty && c == _choice,
                      onSelected: (_) => _choose(c),
                    ),
                  ),
              ],
            ),
          ),
        ),
      if (_failed)
        SliverToBoxAdapter(
          child: Quiet(
            title: 'Can’t load recipes',
            text: 'Check your connection.',
            action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ),
        )
      else if (_dishes == null)
        const SliverFillRemaining(hasScrollBody: false, child: Center(child: ChompingLogo()))
      else if (_dishes!.isEmpty)
        SliverToBoxAdapter(
          child: Quiet(
            title: 'No results for “${_asked.isEmpty ? _choice : _asked}”',
            text: _asked.isEmpty ? 'Try another category' : 'Search by dish, like “pie”',
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          sliver: SliverGrid.builder(
            gridDelegate: dishGrid(context),
            itemCount: _dishes!.length,
            itemBuilder: (context, i) {
              final d = _dishes![i];
              return DishCard(
                key: ValueKey(d.id),
                photo: DishPhoto(title: d.title, url: '${d.imageUrl}/medium'),
                title: d.title,
                onTap: () => _open(d),
              );
            },
          ),
        ),
      if (_dishes?.isNotEmpty ?? false)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            child: Text('Recipes from TheMealDB', style: TextStyle(color: context.faint)),
          ),
        ),
    ],
  );

  Future<void> _open(Dish? dish) async {
    tap();
    final db = context.read<MealDb>();
    final navigator = Navigator.of(context, rootNavigator: true);
    final book = context.read<Cookbook>();
    final recipe = () async {
      final d = dish ?? await db.random();
      final found = d == null ? null : await db.recipe(d);
      if (found == null) throw const FormatException('No recipe');
      return found;
    }();
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => FutureBuilder(
          future: recipe,
          builder: (context, result) {
            if (result.data case final found?) {
              final kept = book.bySource(found.sourceUrl);
              return kept != null
                  ? RecipePage(id: kept.id)
                  : _Found(
                      key: ValueKey(found.sourceUrl),
                      found: found.toRecipe(newId(), DateTime.now()),
                    );
            }
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayOn(Accent.cone),
              child: Scaffold(
                backgroundColor: Accent.cone.color,
                appBar: AppBar(backgroundColor: Colors.transparent, foregroundColor: ink),
                body: Center(
                  child: result.hasError
                      ? Text('Can’t load this recipe', style: display(26, color: ink))
                      : const Padding(
                          padding: EdgeInsets.only(bottom: 80),
                          child: ChompingLogo(size: 132),
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Holds on to one new id, however often the page around it is rebuilt.
class _Found extends StatefulWidget {
  const _Found({super.key, required this.found});

  final Recipe found;

  @override
  State<_Found> createState() => _FoundState();
}

class _FoundState extends State<_Found> {
  late final Recipe _recipe = widget.found;

  @override
  Widget build(BuildContext context) => RecipePage(found: _recipe);
}
