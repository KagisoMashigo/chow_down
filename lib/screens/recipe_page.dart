import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/cookbook.dart';
import '../data/preferences.dart';
import '../data/shopping_list.dart';
import '../recipe/amounts.dart';
import '../recipe/recipe.dart';
import '../recipe/words.dart';
import '../ui/look.dart';
import '../ui/native.dart';
import '../ui/parts.dart';
import '../ui/photo.dart';
import '../ui/timer_bar.dart';
import 'cook_page.dart';
import 'edit_page.dart';

Future<void> openRecipe(BuildContext context, Recipe recipe) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute(builder: (_) => RecipePage(id: recipe.id)));

/// A recipe: one that's kept, by [id], or one just [found] that could be.
class RecipePage extends StatefulWidget {
  const RecipePage({super.key, this.id, this.found, this.photo})
    : assert(id != null || found != null);

  final String? id;
  final Recipe? found;

  /// Of the [found] recipe, from inside the file it was in.
  final Uint8List? photo;

  @override
  State<RecipePage> createState() => _RecipePageState();
}

class _RecipePageState extends State<RecipePage> {
  int? _serves;
  double _times = 1;
  final _got = <String>{};

  /// Held on to, so the page has something to show while it closes after a deletion.
  Recipe? _last;

  /// Waiting for the recipe to be saved.
  late var _photo = widget.photo;

  double _scale(Recipe r) => r.servings == null ? _times : (_serves ?? r.servings!) / r.servings!;

  @override
  Widget build(BuildContext context) {
    final book = context.watch<Cookbook>();
    final kept = book.byId(widget.id ?? widget.found!.id);
    final recipe = kept ?? _last ?? widget.found;
    if (recipe == null) return const Scaffold();
    _last = recipe;
    final accent = Accent.forDish(recipe.title);
    final units = context.watch<Preferences>().units;
    final scale = _scale(recipe);
    final hasPhoto = _photo != null || recipe.imageUrl != null || book.photoOf(recipe) != null;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            stretch: true,
            expandedHeight: hasPhoto ? MediaQuery.sizeOf(context).height * .4 : 120,
            backgroundColor: accent.color,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            systemOverlayStyle: overlayOn(hasPhoto ? Accent.raspberry : accent),
            leading: _Square(
              icon: context.backIcon,
              label: 'Back',
              onTap: () => Navigator.maybePop(context),
            ),
            leadingWidth: 64,
            actions: [
              if (kept != null) ...[
                _Square(
                  icon: kept.favourite ? Icons.favorite : Icons.favorite_border,
                  label: kept.favourite ? 'Remove from favourites' : 'Add to favourites',
                  onTap: () {
                    tap();
                    book.save(kept.copyWith(favourite: !kept.favourite));
                  },
                ),
                Builder(
                  builder: (anchor) => NativeMenu(
                    choices: [
                      const Choice('edit', 'Edit', icon: Icons.edit_outlined),
                      Choice('share', 'Share', icon: context.shareIcon),
                      const Choice('delete', 'Delete', icon: Icons.delete_outline, danger: true),
                    ],
                    onChosen: (what) => _more(anchor, what, kept, scale, units),
                    button: (context, open) =>
                        _Square(icon: context.moreIcon, label: 'More', onTap: open),
                  ),
                ),
              ],
              const SizedBox(width: 12),
            ],
            flexibleSpace: FlexibleSpaceBar(
              stretchModes: const [StretchMode.zoomBackground],
              background: hasPhoto
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Hero(
                          tag: 'photo-${recipe.id}',
                          child: DishPhoto.of(context, recipe, letterSize: 220, bytes: _photo),
                        ),
                        // So the status bar can be read on a white plate.
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment(0, -.45),
                              colors: [Color(0x8C000000), Color(0x00000000)],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ColoredBox(color: accent.color),
            ),
          ),
          SliverToBoxAdapter(
            child: _Title(recipe, accent, onAddPhoto: hasPhoto ? null : () => _addPhoto(kept)),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
            sliver: SliverList.list(
              children: [
                if (recipe.description.isNotEmpty) ...[
                  _Description(recipe.description),
                  const SizedBox(height: 28),
                ],
                if (recipe.ingredients.isNotEmpty) ...[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Ingredients', style: context.texts.headlineMedium),
                      _UnitsButton(units),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _amountStepper(recipe),
                  const SizedBox(height: 8),
                  for (final (i, s) in recipe.ingredients.indexed) ...[
                    if (s.title != null) _Heading(s.title!),
                    for (final (j, line) in s.lines.indexed)
                      _IngredientRow(
                        text: ingredientText(line, scale: scale, units: units),
                        got: _got.contains('$i.$j'),
                        onTap: () {
                          tap();
                          setState(() => _got.remove('$i.$j') ? null : _got.add('$i.$j'));
                        },
                      ),
                  ],
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: () => _shop(recipe, scale, units),
                    icon: const Icon(Icons.shopping_basket_outlined),
                    label: Text(_shopLabel),
                  ),
                  const SizedBox(height: 36),
                ],
                if (recipe.canCook) ...[
                  Text('Method', style: context.texts.headlineMedium),
                  if ((scale - 1).abs() > .001)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Steps show the original amounts and times',
                        style: TextStyle(color: context.faint),
                      ),
                    ),
                  const SizedBox(height: 8),
                  ..._method(recipe, units),
                  const SizedBox(height: 28),
                ],
                if (kept != null) ...[
                  Text('Notes', style: context.texts.headlineMedium),
                  const SizedBox(height: 10),
                  _Notes(kept),
                  if (kept.cooked.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Text(_history(kept), style: TextStyle(color: context.faint, fontSize: 15)),
                  ],
                  const SizedBox(height: 28),
                ],
                if (recipe.sourceUrl != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => launchUrl(
                        Uri.parse(recipe.sourceUrl!),
                        mode: LaunchMode.externalApplication,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(
                        'View on ${recipe.sourceName ?? Uri.parse(recipe.sourceUrl!).host}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TimerBar(),
          if (kept == null || recipe.canCook)
            Material(
              color: context.colors.surface,
              child: SafeArea(
                top: false,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: context.colors.outlineVariant)),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    children: [
                      // Here too, so nobody has to scroll past every ingredient to find it.
                      if (recipe.ingredients.isNotEmpty) ...[
                        IconButton(
                          tooltip: _shopLabel,
                          style: IconButton.styleFrom(
                            foregroundColor: context.colors.onSurface,
                            side: BorderSide(color: context.colors.onSurface, width: 2),
                            shape: square,
                            fixedSize: const Size(56, 56),
                          ),
                          icon: const Icon(Icons.shopping_basket_outlined),
                          onPressed: () => _shop(recipe, scale, units),
                        ),
                        const SizedBox(width: 12),
                      ],
                      if (kept == null)
                        Expanded(
                          child: FilledButton(
                            style: _big(accent),
                            onPressed: () => _keep(recipe),
                            child: const Text('Save recipe'),
                          ),
                        )
                      else
                        Expanded(
                          child: FilledButton(
                            style: _big(accent),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                fullscreenDialog: true,
                                builder: (_) => CookPage(recipe: kept, scale: scale),
                              ),
                            ),
                            child: const Text('Start cooking'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String get _shopLabel => _got.isEmpty ? 'Add to shopping list' : 'Add unticked to shopping list';

  ButtonStyle _big(Accent accent) => FilledButton.styleFrom(
    backgroundColor: accent.color,
    foregroundColor: accent.on,
    minimumSize: const Size.fromHeight(56),
    textStyle: display(20, weight: FontWeight.w700),
  );

  Widget _amountStepper(Recipe r) {
    final (String label, VoidCallback? less, VoidCallback more) = r.servings == null
        ? (
            _times == 1 ? 'Original' : '${formatNumber(_times)} times',
            _times <= .5 ? null : () => _times = _times <= 1 ? .5 : _times - 1,
            () => _times = _times < 1 ? 1 : _times + 1,
          )
        : (
            'Serves ${_serves ?? r.servings}',
            (_serves ?? r.servings!) <= 1 ? null : () => _serves = (_serves ?? r.servings!) - 1,
            () => _serves = (_serves ?? r.servings!) + 1,
          );
    Widget button(IconData icon, String name, VoidCallback? change) => IconButton(
      tooltip: name,
      constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
      onPressed: change == null
          ? null
          : () {
              tap();
              setState(change);
            },
      icon: Icon(icon),
    );
    return Container(
      decoration: BoxDecoration(color: context.colors.surfaceContainer, borderRadius: corners),
      child: Row(
        children: [
          button(Icons.remove, 'Decrease amount', less),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(label, textAlign: TextAlign.center, style: context.texts.titleLarge),
            ),
          ),
          button(Icons.add, 'Increase amount', more),
        ],
      ),
    );
  }

  List<Widget> _method(Recipe r, UnitSystem units) {
    var n = 0;
    return [
      for (final s in r.method) ...[
        if (s.title != null) _Heading(s.title!),
        for (final step in s.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 38,
                  child: Text('${++n}', style: display(24, weight: FontWeight.w800, height: 1.1)),
                ),
                Expanded(child: Text(stepText(step, units), style: context.texts.bodyLarge)),
              ],
            ),
          ),
      ],
    ];
  }

  String _history(Recipe r) {
    final times = switch (r.cooked.length) {
      1 => 'once',
      2 => 'twice',
      final n => '$n times',
    };
    return r.cooked.length == 1
        ? 'Cooked $times, ${dayText(r.cooked.last)}'
        : 'Cooked $times, last ${dayText(r.cooked.last)}';
  }

  Future<void> _keep(Recipe recipe) async {
    final book = context.read<Cookbook>();
    final photo = _photo;
    await book.save(recipe);
    if (photo != null) await book.setPhoto(recipe.id, photo);
    if (mounted) context.say('Recipe saved');
  }

  Future<void> _addPhoto(Recipe? kept) async {
    final book = context.read<Cookbook>();
    final bytes = await (await pickPhoto(context))?.readAsBytes();
    if (bytes == null) return;
    if (kept != null) {
      await book.setPhoto(kept.id, bytes);
    } else if (mounted) {
      setState(() => _photo = bytes);
    }
  }

  void _shop(Recipe r, double scale, UnitSystem units) {
    final missing = [
      for (final (i, s) in r.ingredients.indexed)
        for (final (j, line) in s.lines.indexed)
          if (!_got.contains('$i.$j') && !isFromTheTap(ingredientName(line)))
            ingredientText(line, scale: scale, units: units),
    ];
    if (missing.isEmpty) {
      context.say('Nothing left to add');
      return;
    }
    final list = context.read<ShoppingList>();
    final before = list.lines;
    list.add(missing, recipe: r.title);
    tap();
    context.say(
      '${missing.length} ${missing.length == 1 ? 'item' : 'items'} added to shopping list',
      action: 'Undo',
      onAction: () => list.restore(before),
    );
  }

  Future<void> _more(
    BuildContext anchor,
    String what,
    Recipe r,
    double scale,
    UnitSystem units,
  ) async {
    switch (what) {
      case 'edit':
        Navigator.push(
          context,
          MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => EditPage(recipe: r)),
        );
      case 'share':
        final box = anchor.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            text: recipeAsText(r, scale: scale, units: units),
            subject: r.title,
            sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
      case 'delete':
        final book = context.read<Cookbook>();
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        unawaited(book.remove(r.id));
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 6),
              content: Text('${r.title} deleted'),
              action: SnackBarAction(label: 'Undo', onPressed: () => book.save(r)),
            ),
          );
    }
  }
}

String recipeAsText(Recipe r, {double scale = 1, UnitSystem units = UnitSystem.asWritten}) {
  final serves = r.servings == null ? null : (r.servings! * scale).round();
  var n = 0;
  return [
    r.title,
    [
      if (serves != null) 'Serves $serves',
      if (r.minutes != null) minutesText(r.minutes!),
    ].join(' · '),
    '',
    'Ingredients',
    for (final s in r.ingredients) ...[
      if (s.title != null) '${s.title}:',
      for (final l in s.lines) '• ${ingredientText(l, scale: scale, units: units)}',
    ],
    '',
    'Method',
    for (final s in r.method) ...[
      if (s.title != null) '${s.title}:',
      for (final l in s.lines) '${++n}. ${stepText(l, units)}',
    ],
    if (r.sourceUrl != null) ...['', r.sourceUrl!],
  ].join('\n');
}

/// The name on a block of the dish's colour.
class _Title extends StatelessWidget {
  const _Title(this.recipe, this.accent, {this.onAddPhoto});

  final Recipe recipe;
  final Accent accent;

  /// Null if there's a photo already.
  final VoidCallback? onAddPhoto;

  @override
  Widget build(BuildContext context) {
    final by = [
      ?recipe.author,
      if (recipe.sourceName != recipe.author) ?recipe.sourceName,
    ].join(', ');
    final facts = [
      if (recipe.minutes != null) (Icons.timer_outlined, minutesText(recipe.minutes!)),
      if (recipe.servings != null) (Icons.restaurant, 'Serves ${recipe.servings}'),
    ];
    return ColoredBox(
      color: accent.color,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              recipe.title,
              style: display(
                recipe.title.length > 48 ? 30 : 37,
                weight: FontWeight.w800,
                color: accent.on,
                height: 1.02,
              ),
            ),
            if (by.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(by, style: TextStyle(color: accent.on, fontSize: 16)),
            ],
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 22,
                runSpacing: 8,
                children: [
                  for (final (icon, text) in facts)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: accent.on, size: 22),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            text,
                            style: display(
                              18,
                              weight: FontWeight.w600,
                              color: accent.on,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            if (onAddPhoto != null) ...[
              const SizedBox(height: 18),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onAddPhoto,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                  label: const Text('Add photo'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Square extends StatelessWidget {
  const _Square({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: IconButton(
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          shape: square,
          fixedSize: const Size(44, 44),
        ),
        icon: Icon(icon, size: 22),
        onPressed: onTap,
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 4),
    child: Text(text, style: context.texts.titleLarge),
  );
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({required this.text, required this.got, required this.onTap});

  final String text;
  final bool got;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      checked: got,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tick(on: got),
              const SizedBox(width: 14),
              Expanded(child: AmountText(text, faint: got)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// An ingredient line with its amount in bold.
class AmountText extends StatelessWidget {
  const AmountText(this.text, {super.key, this.faint = false, this.color, this.size = 17});

  final String text;
  final bool faint;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rest = ParsedLine(text).rest;
    final amount = text.endsWith(rest) ? text.substring(0, text.length - rest.length) : '';
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: amount,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: amount.isEmpty ? text : rest),
        ],
      ),
      style: context.texts.bodyLarge!.copyWith(
        fontSize: size,
        height: 1.4,
        color: color ?? (faint ? context.faint : null),
      ),
    );
  }
}

class _UnitsButton extends StatelessWidget {
  const _UnitsButton(this.units);

  final UnitSystem units;

  @override
  Widget build(BuildContext context) => NativeMenu(
    choices: [for (final u in UnitSystem.values) Choice(u, unitsName(u))],
    selected: units,
    onChosen: (u) => context.read<Preferences>().units = u,
    button: (context, open) => Tooltip(
      message: 'Units',
      child: InkWell(
        onTap: open,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: Text(unitsName(units), style: const TextStyle(fontSize: 16))),
              Icon(context.apple ? Icons.unfold_more : Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    ),
  );
}

String unitsName(UnitSystem u) => switch (u) {
  UnitSystem.asWritten => 'Original',
  UnitSystem.metric => 'Metric',
  UnitSystem.us => 'US cups',
};

class _Description extends StatefulWidget {
  const _Description(this.text);

  final String text;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool _all = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => setState(() => _all = !_all),
    child: Text(
      widget.text,
      maxLines: _all ? null : 4,
      overflow: _all ? null : TextOverflow.ellipsis,
      style: context.texts.bodyLarge!.copyWith(color: context.faint),
    ),
  );
}

class _Notes extends StatelessWidget {
  const _Notes(this.recipe);

  final Recipe recipe;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surfaceContainer,
    borderRadius: corners,
    child: InkWell(
      borderRadius: corners,
      onTap: () => _edit(context),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Text(
            recipe.notes.isEmpty ? 'Add notes' : recipe.notes,
            style: context.texts.bodyLarge!.copyWith(
              color: recipe.notes.isEmpty ? context.faint : null,
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _edit(BuildContext context) async {
    final text = TextEditingController(text: recipe.notes);
    final book = context.read<Cookbook>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Notes', style: context.texts.headlineSmall),
              const SizedBox(height: 14),
              TextField(
                controller: text,
                autofocus: true,
                minLines: 4,
                maxLines: 9,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Less salt, 10 more minutes'),
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ],
          ),
        ),
      ),
    );
    // Kept however the sheet was closed, as nobody swipes it away to lose what they wrote.
    final now = book.byId(recipe.id);
    final notes = text.text.trim();
    if (now != null && now.notes != notes) await book.save(now.copyWith(notes: notes));
  }
}
