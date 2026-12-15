import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/shopping_list.dart';
import '../recipe/shopping.dart';
import '../recipe/words.dart';
import '../ui/look.dart';
import '../ui/native.dart';
import '../ui/parts.dart';

/// What to buy, in the order of a walk round the shop.
class ShoppingPage extends StatefulWidget {
  const ShoppingPage({super.key});

  @override
  State<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends State<ShoppingPage> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final items = _text.text
        .split(RegExp(r'[,\n]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty);
    if (items.isEmpty) return;
    context.read<ShoppingList>().add(items);
    _text.clear();
    _focus.requestFocus(); // Nobody needs only one thing.
  }

  void _clear(ShoppingList list) {
    final before = list.lines;
    list.remove(before.where((l) => l.done));
    context.say('Ticked items cleared', action: 'Undo', onAction: () => list.restore(before));
  }

  void _clearAll(ShoppingList list) {
    final before = list.lines;
    list.remove(before);
    context.say('Shopping list cleared', action: 'Undo', onAction: () => list.restore(before));
  }

  @override
  Widget build(BuildContext context) {
    final list = context.watch<ShoppingList>();
    final todo = groupShopping(list.lines.where((l) => !l.done).toList());
    final done = groupShopping(list.lines.where((l) => l.done).toList()).values
        .expand((g) => g)
        .toList();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        AccentBar(
          'Shopping',
          Accent.sorbet,
          actions: [
            if (list.lines.isNotEmpty)
              IconButton(
                tooltip: 'Clear the list',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _clearAll(list),
              ),
            if (todo.isNotEmpty)
              Builder(
                builder: (context) => IconButton(
                  tooltip: 'Share the list',
                  icon: Icon(context.shareIcon),
                  onPressed: () {
                    final box = context.findRenderObject() as RenderBox?;
                    SharePlus.instance.share(
                      ShareParams(
                        text: shoppingAsText(todo),
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(width: 8),
          ],
        ),
        SliverToBoxAdapter(
          child: ColoredBox(
            color: Accent.sorbet.color,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
              child: TextField(
                controller: _text,
                focusNode: _focus,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.sentences,
                onEditingComplete: _add,
                style: const TextStyle(color: ink, fontSize: 17),
                cursorColor: ink,
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  hintText: 'Add an item',
                  hintStyle: const TextStyle(color: Color(0xFF62625E)),
                  focusedBorder: const OutlineInputBorder(
                    borderRadius: corners,
                    borderSide: BorderSide(width: 2, color: ink),
                  ),
                  suffixIcon: IconButton(
                    tooltip: 'Add',
                    icon: const Icon(Icons.add, color: ink),
                    onPressed: _add,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (list.lines.isEmpty)
          const SliverToBoxAdapter(
            child: Quiet(title: 'Shopping list is empty', text: 'Add ingredients from a recipe'),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          sliver: SliverList.list(
            children: [
              for (final MapEntry(key: aisle, value: groups) in todo.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 4),
                  child: Text(aisle.label, style: context.texts.titleLarge),
                ),
                for (final g in groups) _Row(g, list, key: ValueKey('todo ${g.name}')),
              ],
              if (todo.isEmpty && done.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text('All items ticked', style: context.texts.headlineMedium),
                ),
              if (done.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text('In basket', style: context.texts.titleLarge)),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => _clear(list),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
                for (final g in done) _Row(g, list, key: ValueKey('done ${g.name}')),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }
}

String shoppingAsText(Map<Aisle, List<ShoppingGroup>> groups) => [
  for (final e in groups.entries) ...[
    e.key.label,
    for (final g in e.value) '• ${[g.name, if (g.amount.isNotEmpty) g.amount].join(', ')}',
    '',
  ],
].join('\n').trim();

class _Row extends StatelessWidget {
  const _Row(this.group, this.list, {super.key});

  final ShoppingGroup group;
  final ShoppingList list;

  @override
  Widget build(BuildContext context) {
    final done = group.done;
    final name = '${group.name[0].toUpperCase()}${group.name.substring(1)}';
    return Dismissible(
      key: ValueKey(group.lines.first.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Accent.raspberry.color,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) {
        final before = list.lines;
        list.remove(group.lines);
        context.say('$name removed', action: 'Undo', onAction: () => list.restore(before));
      },
      child: MergeSemantics(
        child: Semantics(
          checked: done,
          child: InkWell(
            onTap: () {
              tap();
              list.tick(group.lines, !done);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Tick(on: done),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: context.texts.bodyLarge!.copyWith(
                            fontSize: 18,
                            height: 1.25,
                            color: done ? context.faint : null,
                            decoration: done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        if (group.recipes.isNotEmpty && !done)
                          Text(
                            group.recipes.join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.bodySmall!.copyWith(color: context.faint),
                          ),
                      ],
                    ),
                  ),
                  if (group.amount.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Text(
                        group.amount,
                        textAlign: TextAlign.end,
                        style: display(
                          18,
                          weight: FontWeight.w600,
                          color: done ? context.faint : null,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
