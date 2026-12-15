import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// The app looks like itself everywhere, but menus, dialogs, icons and scrolling are the phone's.
extension Native on BuildContext {
  bool get apple => Theme.of(this).platform == TargetPlatform.iOS;

  IconData get backIcon => apple ? Icons.arrow_back_ios_new : Icons.arrow_back;
  IconData get shareIcon => apple ? Icons.ios_share : Icons.share_outlined;
  IconData get moreIcon => apple ? Icons.more_horiz : Icons.more_vert;
}

/// One thing to pick from a menu.
class Choice<T> {
  const Choice(this.value, this.label, {this.icon, this.danger = false});

  final T value;
  final String label;
  final IconData? icon;
  final bool danger;
}

/// A menu that opens from a button: a pull-down menu on iPhone, a popup menu on Android.
class NativeMenu<T> extends StatelessWidget {
  const NativeMenu({
    super.key,
    required this.choices,
    required this.onChosen,
    required this.button,
    this.selected,
  });

  final List<Choice<T>> choices;
  final ValueChanged<T> onChosen;

  /// Marked with a tick.
  final T? selected;

  /// Draws the button, which calls `open`.
  final Widget Function(BuildContext context, VoidCallback open) button;

  @override
  Widget build(BuildContext context) {
    if (!context.apple) {
      return Builder(builder: (context) => button(context, () => _popUp(context)));
    }
    return CupertinoMenuAnchor(
      menuChildren: [
        for (final c in choices)
          CupertinoMenuItem(
            isDestructiveAction: c.danger,
            leading: selected == null
                ? null
                : c.value == selected
                ? const Icon(CupertinoIcons.check_mark, size: 18)
                : const SizedBox.shrink(),
            trailing: c.icon == null ? null : Icon(c.icon),
            onPressed: () => onChosen(c.value),
            child: Text(c.label),
          ),
      ],
      builder: (context, menu, _) =>
          button(context, () => menu.isOpen ? menu.close() : menu.open()),
    );
  }

  Future<void> _popUp(BuildContext context) async {
    final box = context.findRenderObject()! as RenderBox;
    final screen = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final chosen = await showMenu<T>(
      context: context,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset.zero, ancestor: screen) & box.size,
        Offset.zero & screen.size,
      ),
      initialValue: selected,
      items: [
        for (final c in choices)
          PopupMenuItem(
            value: c.value,
            child: Row(
              children: [
                if (c.icon != null) ...[
                  Icon(c.icon, color: c.danger ? context.colors.error : null),
                  const SizedBox(width: 14),
                ],
                Flexible(
                  child: Text(
                    c.label,
                    style: c.danger ? TextStyle(color: context.colors.error) : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (chosen != null && context.mounted) onChosen(chosen);
  }
}

/// Choices from the bottom of the screen: an action sheet on iPhone, a bottom sheet on Android.
Future<T?> choose<T>(BuildContext context, List<Choice<T>> choices) => context.apple
    ? showCupertinoModalPopup<T>(
        context: context,
        builder: (context) => CupertinoActionSheet(
          actions: [
            for (final c in choices)
              CupertinoActionSheetAction(
                isDestructiveAction: c.danger,
                onPressed: () => Navigator.pop(context, c.value),
                child: Text(c.label),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ),
      )
    : showModalBottomSheet<T>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in choices)
                ListTile(
                  minTileHeight: 58,
                  leading: c.icon == null ? null : Icon(c.icon),
                  title: Text(c.label),
                  textColor: c.danger ? context.colors.error : null,
                  iconColor: c.danger ? context.colors.error : null,
                  onTap: () => Navigator.pop(context, c.value),
                ),
            ],
          ),
        ),
      );

/// Asks before doing something. [danger] marks the answer that can't be undone. With [password],
/// there's a field to type one in.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? text,
  required String yes,
  String no = 'Cancel',
  bool danger = false,
  TextEditingController? password,
}) async {
  Widget? content(BuildContext context) {
    if (password == null) return text == null ? null : Text(text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: context.apple ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        if (text != null) ...[Text(text), const SizedBox(height: 16)],
        if (context.apple)
          CupertinoTextField(
            controller: password,
            obscureText: true,
            placeholder: 'Password',
            autofillHints: const [AutofillHints.password],
          )
        else
          TextField(
            controller: password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(hintText: 'Password'),
          ),
      ],
    );
  }

  Widget action(BuildContext context, String label, bool answer) {
    void close() => Navigator.pop(context, answer);
    final red = danger && answer;
    return context.apple
        ? CupertinoDialogAction(isDestructiveAction: red, onPressed: close, child: Text(label))
        : TextButton(
            style: red ? TextButton.styleFrom(foregroundColor: context.colors.error) : null,
            onPressed: close,
            child: Text(label),
          );
  }

  return await showAdaptiveDialog<bool>(
        context: context,
        builder: (context) => AlertDialog.adaptive(
          title: Text(title),
          content: content(context),
          actions: [action(context, no, false), action(context, yes, true)],
        ),
      ) ??
      false;
}

/// On iPhone, scrolling puts the keyboard away.
class NativeScrolling extends MaterialScrollBehavior {
  const NativeScrolling();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(BuildContext context) =>
      context.apple
      ? ScrollViewKeyboardDismissBehavior.onDrag
      : super.getKeyboardDismissBehavior(context);
}
