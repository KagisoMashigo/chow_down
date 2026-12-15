import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/cookbook.dart';
import '../data/preferences.dart';
import '../data/timers.dart';
import '../recipe/amounts.dart';
import '../recipe/recipe.dart';
import '../recipe/words.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import '../ui/native.dart';
import '../ui/parts.dart';
import '../ui/timer_bar.dart';
import 'recipe_page.dart';

/// One step at a time, big enough to read from the other side of the kitchen, in a colour
/// that changes with every step. The screen stays on.
class CookPage extends StatefulWidget {
  const CookPage({super.key, required this.recipe, this.scale = 1});

  final Recipe recipe;
  final double scale;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> {
  final _pages = PageController();
  final _got = <int>{};
  int _page = 0;

  Recipe get _recipe => widget.recipe;
  late final _steps = [
    for (final s in _recipe.method)
      for (final line in s.lines) (s.title, line),
  ];
  bool get _hasList => _recipe.ingredientLines.isNotEmpty;

  /// What to get out, the steps, and the end.
  int get _count => _steps.length + (_hasList ? 1 : 0) + 1;
  int get _first => _hasList ? 1 : 0;

  Accent _accent(int page) => page == _count - 1
      ? const Accent(Colors.black, Colors.white)
      : Accent.all[(Accent.indexFor(_recipe.title) + page) % Accent.all.length];

  @override
  void initState() {
    super.initState();
    _wake(true);
  }

  @override
  void dispose() {
    _wake(false);
    _pages.dispose();
    super.dispose();
  }

  Future<void> _wake(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (e) {
      debugPrint('Wakelock: $e');
    }
  }

  void _go(int page) {
    if (page < 0 || page >= _count) return;
    HapticFeedback.lightImpact();
    context.still
        ? _pages.jumpToPage(page)
        : _pages.animateToPage(
            page,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
  }

  Future<void> _finish(String notes) async {
    final book = context.read<Cookbook>();
    final navigator = Navigator.of(context);
    final now = book.byId(_recipe.id);
    if (now != null) {
      await book.save(
        now.copyWith(
          cooked: [...now.cooked, DateTime.now()],
          notes: notes.trim().isEmpty
              ? null
              : [if (now.notes.isNotEmpty) now.notes, notes.trim()].join('\n'),
        ),
      );
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final units = context.watch<Preferences>().units;
    return AnimatedBuilder(
      animation: _pages,
      builder: (context, child) {
        final at = _pages.hasClients && _pages.position.haveDimensions
            ? _pages.page ?? _page.toDouble()
            : _page.toDouble();
        final from = at.floor().clamp(0, _count - 1), to = at.ceil().clamp(0, _count - 1);
        return Scaffold(
          backgroundColor: Color.lerp(_accent(from).color, _accent(to).color, at - from),
          body: child,
        );
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayOn(_accent(_page)),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _top(),
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: _count,
                  onPageChanged: (p) => setState(() => _page = p),
                  itemBuilder: (context, p) {
                    if (p == _count - 1) return _Finish(onDone: _finish);
                    if (p < _first) return _list(units);
                    return _step(p - _first, _accent(p), units);
                  },
                ),
              ),
              if (_page < _count - 1) _buttons(),
              const TimerBar(),
              if (context.select<Timers, bool>((t) => t.all.isEmpty))
                SizedBox(height: MediaQuery.paddingOf(context).bottom)
              else
                ColoredBox(
                  color: Colors.black,
                  child: SizedBox(
                    height: MediaQuery.paddingOf(context).bottom,
                    width: double.infinity,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _top() {
    final on = _accent(_page).on;
    final step = _page - _first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Stop cooking',
            color: on,
            iconSize: 28,
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              label: step < 0 || step >= _steps.length
                  ? null
                  : 'Step ${step + 1} of ${_steps.length}',
              excludeSemantics: true,
              child: Row(
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: EdgeInsets.symmetric(horizontal: _steps.length > 14 ? 1 : 2),
                        color: on.withValues(alpha: i <= step ? 1 : .28),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buttons() {
    final accent = _accent(_page);
    final next = _page == _count - 2
        ? 'Finish'
        : _page < _first
        ? 'Start'
        : 'Next';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          if (_page > 0) ...[
            SizedBox(
              height: 72,
              width: 88,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent.on,
                  side: BorderSide(color: accent.on, width: 2),
                  padding: EdgeInsets.zero,
                ),
                onPressed: () => _go(_page - 1),
                child: Icon(context.backIcon, size: 30, semanticLabel: 'Back'),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: SizedBox(
              height: 72,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent.on == ink ? ink : Colors.white,
                  foregroundColor: accent.on == ink ? Colors.white : ink,
                  textStyle: display(25),
                ),
                onPressed: () => _go(_page + 1),
                child: Text(next),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(UnitSystem units) {
    final accent = _accent(0);
    var i = 0;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
      children: [
        Text(
          'Get your ingredients ready',
          style: display(36, weight: FontWeight.w800, color: accent.on),
        ),
        const SizedBox(height: 14),
        for (final s in _recipe.ingredients) ...[
          if (s.title != null)
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Text(s.title!, style: display(21, color: accent.on)),
            ),
          for (final line in s.lines) _getOut(i++, line, accent, units),
        ],
      ],
    );
  }

  Widget _getOut(int i, String line, Accent accent, UnitSystem units) => MergeSemantics(
    child: Semantics(
      checked: _got.contains(i),
      child: InkWell(
        onTap: () {
          tap();
          setState(() => _got.remove(i) ? null : _got.add(i));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tick(on: _got.contains(i), color: accent.on, onColor: accent.color),
              const SizedBox(width: 14),
              Expanded(
                child: AmountText(
                  ingredientText(line, scale: widget.scale, units: units),
                  color: accent.on,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _step(int i, Accent accent, UnitSystem units) {
    final (section, raw) = _steps[i];
    final lines = _recipe.ingredientLines;
    final needed = ingredientsInStep(raw, lines);
    return LayoutBuilder(
      builder: (context, size) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: size.maxHeight - 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section == null ? 'Step ${i + 1}' : 'Step ${i + 1}, $section',
                    style: display(19, weight: FontWeight.w600, color: accent.on, height: 1.2),
                  ),
                  const SizedBox(height: 14),
                  _StepText(stepText(raw, units), accent: accent, recipeId: _recipe.id),
                ],
              ),
              if (needed.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 26),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: accent.on, width: 2)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final n in needed)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: AmountText(
                                ingredientText(lines[n], scale: widget.scale, units: units),
                                color: accent.on,
                                size: 18,
                              ),
                            ),
                        ],
                      ),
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

/// A step, with each time in it as a button that starts a timer.
class _StepText extends StatelessWidget {
  const _StepText(this.text, {required this.accent, required this.recipeId});

  final String text;
  final Accent accent;
  final String recipeId;

  @override
  Widget build(BuildContext context) {
    final size = switch (text.length) {
      < 80 => 38.0,
      < 150 => 32.0,
      < 260 => 27.0,
      < 420 => 23.0,
      _ => 20.0,
    };
    final style = display(
      size,
      weight: FontWeight.w600,
      color: accent.on,
      height: 1.22,
    ).copyWith(letterSpacing: -.2);
    final timers = context.watch<Timers>();
    final spans = <InlineSpan>[];
    var at = 0;
    for (final t in timesInStep(text)) {
      final words = text.substring(t.start, t.end);
      final label = _label(t);
      final going = timers.running(recipeId, label);
      spans
        ..add(TextSpan(text: text.substring(at, t.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Semantics(
              button: true,
              label: going == null ? 'Start a timer for $words' : '$words, timer started',
              excludeSemantics: true,
              child: Material(
                color: accent.on,
                borderRadius: corners,
                child: InkWell(
                  borderRadius: corners,
                  onTap: going != null
                      ? null
                      : () {
                          HapticFeedback.mediumImpact();
                          timers.start(label, t.duration, recipeId: recipeId);
                        },
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: size * .3, vertical: size * .08),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          going == null ? Icons.timer_outlined : Icons.check,
                          color: accent.color,
                          size: size * .8,
                        ),
                        SizedBox(width: size * .2),
                        // Scaled once already, by the text it sits in.
                        Flexible(
                          child: Text(
                            words,
                            textScaler: TextScaler.noScaling,
                            style: style.copyWith(color: accent.color),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      at = t.end;
    }
    spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(children: spans), style: style);
  }

  /// The part of the sentence the time is in: "Simmer for 20 minutes".
  String _label(StepTime t) {
    final before = text
        .substring(0, t.start)
        .split(RegExp(r'[.;!]\s|,\s(?:then|and)\s|\bthen\s'))
        .last
        .trim();
    final words = '$before ${text.substring(t.start, t.end)}'.trim();
    return '${words[0].toUpperCase()}${words.substring(1)}';
  }
}

class _Finish extends StatefulWidget {
  const _Finish({required this.onDone});

  final Future<void> Function(String notes) onDone;

  @override
  State<_Finish> createState() => _FinishState();
}

class _FinishState extends State<_Finish> with SingleTickerProviderStateMixin {
  final _notes = TextEditingController();
  late final _bite = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!context.still && _bite.value == 0) _bite.forward();
  }

  @override
  void dispose() {
    _bite.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: AnimatedBuilder(
          animation: _bite,
          // Two bites, then it's shut.
          builder: (context, _) {
            final t = _bite.value * 2;
            return Logo(size: 132, open: 1 - (2 * (t - t.floor()) - 1).abs());
          },
        ),
      ),
      const SizedBox(height: 34),
      Text(
        'Recipe finished',
        style: display(48, weight: FontWeight.w800, color: Colors.white, height: 1),
      ),
      const SizedBox(height: 26),
      const Text('Notes for next time', style: TextStyle(color: Colors.white, fontSize: 18)),
      const SizedBox(height: 10),
      TextField(
        controller: _notes,
        minLines: 3,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(color: ink, fontSize: 17),
        cursorColor: ink,
        decoration: const InputDecoration(
          fillColor: Colors.white,
          hintText: 'More garlic. Always more garlic.',
          hintStyle: TextStyle(color: Color(0xFF62625E)),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Accent.mango.color,
          foregroundColor: ink,
          minimumSize: const Size.fromHeight(64),
          textStyle: display(22),
        ),
        onPressed: _saving
            ? null
            : () {
                setState(() => _saving = true);
                HapticFeedback.heavyImpact();
                widget.onDone(_notes.text);
              },
        child: const Text('Done'),
      ),
    ],
  );
}
