import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/cookbook.dart';
import '../recipe/recipe.dart';
import 'look.dart';

/// A page's coloured top, with its name in big letters that shrink as you scroll.
class AccentBar extends StatelessWidget {
  const AccentBar(this.title, this.accent, {super.key, this.actions = const []});

  final String title;
  final Accent accent;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SliverAppBar(
    pinned: true,
    expandedHeight: 132,
    backgroundColor: accent.color,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    foregroundColor: accent.on,
    systemOverlayStyle: overlayOn(accent),
    actions: actions,
    flexibleSpace: FlexibleSpaceBar(
      titlePadding: const EdgeInsetsDirectional.only(start: 20, bottom: 14),
      centerTitle: false,
      expandedTitleScale: 1.9,
      title: Text(
        title,
        style: display(22, weight: FontWeight.w800, color: accent.on),
      ),
    ),
  );
}

/// The photo of a dish, or a block of its colour with its initial.
class DishPhoto extends StatelessWidget {
  const DishPhoto({super.key, required this.title, this.file, this.url, this.letterSize = 120});

  /// Of a recipe, kept or not.
  factory DishPhoto.of(BuildContext context, Recipe recipe, {Key? key, double letterSize = 120}) =>
      DishPhoto(
        key: key,
        title: recipe.title,
        file: context.read<Cookbook>().photoOf(recipe),
        url: recipe.imageUrl,
        letterSize: letterSize,
      );

  final String title;
  final File? file;
  final String? url;
  final double letterSize;

  @override
  Widget build(BuildContext context) {
    final accent = Accent.forDish(title);
    final letter =
        RegExp(r'[\p{L}\p{N}]', unicode: true).firstMatch(title)?[0]?.toUpperCase() ?? '?';
    final blank = ClipRect(
      child: ColoredBox(
        color: accent.color,
        child: SizedBox.expand(
          child: OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            alignment: const Alignment(.9, .6),
            child: ExcludeSemantics(
              child: Text(
                letter,
                textScaler: TextScaler.noScaling,
                style: display(
                  letterSize * 1.6,
                  weight: FontWeight.w800,
                  color: accent.on.withValues(alpha: .16),
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (file == null && url == null) return blank;
    return LayoutBuilder(
      builder: (context, size) {
        final width = (size.maxWidth * MediaQuery.devicePixelRatioOf(context)).round().clamp(
          1,
          2000,
        );
        final ImageProvider source = file != null
            ? FileImage(file!)
            : NetworkImage(url!) as ImageProvider;
        return Image(
          image: ResizeImage(source, width: width, policy: ResizeImagePolicy.fit),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => blank,
          frameBuilder: (context, child, frame, now) => now || context.still
              ? child
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: context.colors.surfaceContainer),
                    AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 250),
                      child: child,
                    ),
                  ],
                ),
        );
      },
    );
  }
}

/// A dish in a grid: the photo, its name, and one thing to know about it.
class DishCard extends StatelessWidget {
  const DishCard({
    super.key,
    required this.photo,
    required this.title,
    this.detail,
    this.badge,
    required this.onTap,
    this.onLongPress,
  });

  final Widget photo;
  final String title;
  final String? detail;
  final Widget? badge;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: corners,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: corners,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  photo,
                  if (badge != null) PositionedDirectional(top: 8, end: 8, child: badge!),
                ],
              ),
            ),
          ),
          SizedBox(
            height: _dishWords(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium,
                ),
                if (detail != null)
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall!.copyWith(color: context.faint),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Room for two lines of a name and one of detail, at the person's own text size, so the
/// photos in a row are all as tall.
double _dishWords(BuildContext context) {
  final text = MediaQuery.textScalerOf(context);
  return text.scale(17) * 1.2 * 2 + text.scale(13) * 1.35 + 12;
}

/// Two dishes across on a phone, more where there's room.
SliverGridDelegate dishGrid(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width - 40;
  final count = (width / 210).ceil().clamp(2, 5);
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: count,
    crossAxisSpacing: 14,
    mainAxisSpacing: 12,
    mainAxisExtent: (width - 14 * (count - 1)) / count * 1.05 + _dishWords(context),
  );
}

/// A message in the middle of an otherwise empty page.
class Quiet extends StatelessWidget {
  const Quiet({super.key, required this.title, this.text, this.action});

  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 48, 20, 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: context.texts.headlineMedium),
        if (text != null) ...[
          const SizedBox(height: 10),
          Text(text!, style: context.texts.bodyLarge!.copyWith(color: context.faint)),
        ],
        if (action != null) ...[const SizedBox(height: 22), action!],
      ],
    ),
  );
}

/// The box you tick: square, and it fills in.
class Tick extends StatelessWidget {
  const Tick({super.key, required this.on, this.color, this.onColor});

  final bool on;
  final Color? color, onColor;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.onSurface;
    return AnimatedContainer(
      duration: Duration(milliseconds: context.still ? 0 : 140),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        borderRadius: corners,
        border: Border.all(color: c, width: 2),
        color: on ? c : Colors.transparent,
      ),
      child: on ? Icon(Icons.check, size: 18, color: onColor ?? context.colors.surface) : null,
    );
  }
}

void tap() => HapticFeedback.selectionClick();

/// "45 min", "1 h 20".
String minutesText(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m';
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September',
  'October', 'November', 'December', //
];

/// "today", "yesterday", "on 4 March", "on 4 March 2025".
String dayText(DateTime date, {DateTime? now}) {
  final d = date.toLocal(), n = now ?? DateTime.now();
  final days = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (days == 0) return 'today';
  if (days == 1) return 'yesterday';
  return 'on ${d.day} ${_months[d.month - 1]}${d.year == n.year ? '' : ' ${d.year}'}';
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  String no = 'Cancel',
}) async =>
    await showAdaptiveDialog<bool>(
      context: context,
      builder: (context) => AlertDialog.adaptive(
        title: Text(title),
        content: text == null ? null : Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;
