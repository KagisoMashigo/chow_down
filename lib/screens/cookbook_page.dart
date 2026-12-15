import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../recipe/recipe.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import 'add_page.dart';
import 'recipe_page.dart';
import 'shell.dart';

enum _Show {
  all('All'),
  favourites('Favourites'),
  quick('30 min or less'),
  untried('Not cooked yet');

  const _Show(this.label);
  final String label;
}

class CookbookPage extends StatefulWidget {
  const CookbookPage({super.key});

  @override
  State<CookbookPage> createState() => _CookbookPageState();
}

class _CookbookPageState extends State<CookbookPage> {
  final _search = TextEditingController();
  _Show _show = _Show.all;
  String? _tag;
  int _turn = Random().nextInt(1000);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Recipe> _matching(List<Recipe> all) {
    final words = _search.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return all.where((r) {
      final fits = switch (_show) {
        _Show.all => true,
        _Show.favourites => r.favourite,
        _Show.quick => (r.minutes ?? 999) <= 30,
        _Show.untried => r.cooked.isEmpty,
      };
      if (!fits || (_tag != null && !r.tags.contains(_tag))) return false;
      if (words.isEmpty) return true;
      // Ingredients too: "what can I do with these leeks?"
      final text = [
        r.title,
        ...r.tags,
        ?r.sourceName,
        r.notes,
        ...r.ingredientLines,
      ].join(' ').toLowerCase();
      return words.every(text.contains);
    }).toList();
  }

  /// Something to cook tonight: favourites and things not made lately come up more.
  Recipe? _idea(List<Recipe> all) {
    final can = all.where((r) => r.canCook).toList();
    if (can.length < 3) return null;
    final now = DateTime.now();
    int weight(Recipe r) {
      final last = r.cooked.lastOrNull;
      if (last != null && now.difference(last).inDays < 10) return 0;
      return r.favourite ? 3 : 1;
    }

    final lot = [for (final r in can) ...List.filled(weight(r), r)];
    return lot.isEmpty ? null : lot[_turn * 7 % lot.length];
  }

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Cookbook>();
    if (book.isEmpty) return const _Welcome();
    final all = book.recipes;
    final found = _matching(all);
    final searching = _search.text.isNotEmpty || _show != _Show.all || _tag != null;
    final idea = searching ? null : _idea(all);
    final counts = <String, int>{};
    for (final t in all.expand((r) => r.tags)) {
      counts[t] = (counts[t] ?? 0) + 1;
    }
    final tags = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        AccentBar(
          'Cookbook',
          Accent.mango,
          actions: const [Padding(padding: EdgeInsets.only(right: 20), child: Logo(size: 44))],
        ),
        SliverToBoxAdapter(
          child: ColoredBox(
            color: Accent.mango.color,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
              child: TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: ink, fontSize: 17),
                cursorColor: ink,
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  hintText: 'Search recipes or ingredients',
                  hintStyle: const TextStyle(color: Color(0xFF62625E)),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: corners,
                    borderSide: BorderSide(width: 2, color: ink),
                  ),
                  prefixIcon: const Icon(Icons.search, color: ink),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close, color: ink),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
            child: Row(
              children: [
                for (final s in _Show.values)
                  if (s == _Show.all ||
                      all.any(
                        (r) => switch (s) {
                          _Show.favourites => r.favourite,
                          _Show.quick => (r.minutes ?? 999) <= 30,
                          _ => r.cooked.isEmpty && all.any((r) => r.cooked.isNotEmpty),
                        },
                      ) ||
                      _show == s)
                    _chip(
                      s.label,
                      s == _Show.all ? !searching || (_show == s && _tag == null) : _show == s,
                      () {
                        _show = _show == s ? _Show.all : s;
                        if (s == _Show.all) _tag = null;
                      },
                    ),
                for (final t in tags.take(14))
                  _chip(
                    '${t[0].toUpperCase()}${t.substring(1)}',
                    _tag == t,
                    () => _tag = _tag == t ? null : t,
                  ),
              ],
            ),
          ),
        ),
        if (idea != null)
          SliverToBoxAdapter(child: _Tonight(idea, onAgain: () => setState(() => _turn++))),
        if (found.isEmpty)
          SliverToBoxAdapter(
            child: Quiet(
              title: _search.text.isEmpty ? 'No recipes here' : 'No results for “${_search.text}”',
              action: OutlinedButton(
                onPressed: () => setState(() {
                  _search.clear();
                  _show = _Show.all;
                  _tag = null;
                }),
                child: const Text('Show all recipes'),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
            sliver: SliverGrid.builder(
              gridDelegate: dishGrid(context),
              itemCount: found.length,
              itemBuilder: (context, i) {
                final r = found[i];
                return DishCard(
                  key: ValueKey(r.id),
                  photo: Hero(tag: 'photo-${r.id}', child: DishPhoto.of(context, r)),
                  title: r.title,
                  detail: [
                    if (r.minutes != null) minutesText(r.minutes!),
                    if (r.sourceName != null) r.sourceName!,
                  ].join(' · '),
                  badge: r.favourite
                      ? const ColoredBox(
                          color: Colors.black,
                          child: Padding(
                            padding: EdgeInsets.all(5),
                            child: Icon(
                              Icons.favorite,
                              size: 16,
                              color: Colors.white,
                              semanticLabel: 'Favourite',
                            ),
                          ),
                        )
                      : null,
                  onTap: () => openRecipe(context, r),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _chip(String label, bool on, VoidCallback change) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: (_) {
        tap();
        setState(change);
      },
    ),
  );
}

/// One suggestion, in the dish's own colour.
class _Tonight extends StatelessWidget {
  const _Tonight(this.recipe, {required this.onAgain});

  final Recipe recipe;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final accent = Accent.forDish(recipe.title);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 22),
      child: Material(
        color: accent.color,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openRecipe(context, recipe),
          child: Stack(
            children: [
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerEnd,
                  widthFactor: .44,
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: context.still ? 0 : 220),
                    layoutBuilder: (child, old) =>
                        Stack(fit: StackFit.expand, children: [...old, ?child]),
                    child: DishPhoto.of(context, recipe, key: ValueKey(recipe.id)),
                  ),
                ),
              ),
              FractionallySizedBox(
                widthFactor: .56,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Suggestion', style: TextStyle(color: accent.on, fontSize: 15)),
                      const SizedBox(height: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 84),
                        child: Text(
                          recipe.title,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: display(25, weight: FontWeight.w800, color: accent.on),
                        ),
                      ),
                      const SizedBox(height: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: accent.on,
                          padding: EdgeInsets.zero,
                          textStyle: display(15, weight: FontWeight.w600),
                        ),
                        onPressed: () {
                          tap();
                          onAgain();
                        },
                        icon: const Icon(Icons.refresh, size: 20),
                        label: const Text('Show another'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The first thing anyone sees: what it does, and the place to do it.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: overlayOn(Accent.raspberry),
    child: ColoredBox(
      color: Accent.raspberry.color,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, size) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: size.maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Logo(size: 104),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Every recipe you love, ready to cook.',
                            style: display(
                              46,
                              weight: FontWeight.w800,
                              color: Colors.white,
                              height: .98,
                            ),
                          ),
                          const SizedBox(height: 18),
                          const Text(
                            'Paste a link to save a recipe',
                            style: TextStyle(color: Colors.white, fontSize: 18, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(58),
                          ),
                          onPressed: () => openAdd(context),
                          child: const Text('Add your first recipe'),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () =>
                                    context.findAncestorStateOfType<ShellState>()?.go(1),
                                child: const Text('Browse recipes'),
                              ),
                            ),
                            Expanded(
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  padding: EdgeInsets.zero,
                                ),
                                onPressed: () =>
                                    context.findAncestorStateOfType<ShellState>()?.go(3),
                                child: const Text('Sign in'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
