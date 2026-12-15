import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/cookbook.dart';
import '../data/preferences.dart';
import '../recipe/amounts.dart';
import '../sync/account.dart';
import '../sync/cloud_sync.dart';
import '../ui/logo.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import 'recipe_page.dart';
import 'sign_in_page.dart';

class YouPage extends StatelessWidget {
  const YouPage({super.key});

  @override
  Widget build(BuildContext context) {
    final account = context.watch<Account>();
    final prefs = context.watch<Preferences>();
    final book = context.watch<Cookbook>();
    return CustomScrollView(
      slivers: [
        const AccentBar('You', Accent.leaf),
        SliverToBoxAdapter(child: _AccountBlock(account)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 40),
          sliver: SliverList.list(
            children: [
              Text('Units', style: context.texts.titleLarge),
              const SizedBox(height: 10),
              _Choice(
                values: UnitSystem.values,
                value: prefs.units,
                name: unitsName,
                onChanged: (v) => prefs.units = v,
              ),
              const SizedBox(height: 28),
              Text('Theme', style: context.texts.titleLarge),
              const SizedBox(height: 10),
              _Choice(
                values: ThemeMode.values,
                value: prefs.theme,
                name: (t) => switch (t) {
                  ThemeMode.system => 'System',
                  ThemeMode.light => 'Light',
                  ThemeMode.dark => 'Dark',
                },
                onChanged: (v) => prefs.theme = v,
              ),
              const SizedBox(height: 28),
              Text('Your recipes', style: context.texts.titleLarge),
              const SizedBox(height: 4),
              if (!book.isEmpty)
                Builder(
                  builder: (context) =>
                      _Action(Icons.save_alt, 'Export recipes', () => _export(context, book)),
                ),
              _Action(Icons.file_open_outlined, 'Import recipes', () => _import(context, book)),
              if (account.signedIn) ...[
                const SizedBox(height: 28),
                Text('Account', style: context.texts.titleLarge),
                const SizedBox(height: 4),
                _Action(Icons.logout, 'Sign out', () async {
                  if (!await confirm(
                    context,
                    title: 'Sign out?',
                    text: 'Recipes stay on this phone',
                    yes: 'Sign out',
                  )) {
                    return;
                  }
                  try {
                    await account.signOut();
                  } on AccountException catch (e) {
                    if (context.mounted) context.say(e.message);
                  }
                }),
                _Action(
                  Icons.delete_outline,
                  'Delete account',
                  () => _delete(context, account),
                  danger: true,
                ),
              ],
              const SizedBox(height: 40),
              const Align(alignment: Alignment.centerLeft, child: Logo(size: 84)),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    textStyle: const TextStyle(
                      fontFamily: 'Lato',
                      fontSize: 15,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                  onPressed: () => showLicensePage(context: context, applicationName: 'Chow Down'),
                  child: const Text('Open source licences'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _export(BuildContext context, Cookbook book) async {
    final box = context.findRenderObject() as RenderBox?;
    final now = DateTime.now();
    final name =
        'chow-down-${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}.json';
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(jsonEncode(book.export())),
            mimeType: 'application/json',
            name: name,
          ),
        ],
        fileNameOverrides: [name],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _import(BuildContext context, Cookbook book) async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Chow Down',
          extensions: ['json'],
          mimeTypes: ['application/json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null) return;
    String message;
    try {
      final added = await book.import(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
      message = switch (added) {
        0 => 'All recipes already saved',
        1 => '1 recipe imported',
        _ => '$added recipes imported',
      };
    } catch (_) {
      message = 'Not a Chow Down export file';
    }
    if (context.mounted) context.say(message);
  }

  Future<void> _delete(BuildContext context, Account account) async {
    final password = TextEditingController();
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete account?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your account and backed-up recipes are deleted for good. Recipes on this phone stay.',
            ),
            if (account.usesPassword) ...[
              const SizedBox(height: 16),
              TextField(
                controller: password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(hintText: 'Password'),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.colors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    String? message;
    try {
      if (await account.delete(password: password.text)) message = 'Account deleted';
    } on AccountException catch (e) {
      message = e.message;
    }
    if (message != null && context.mounted) context.say(message);
  }
}

class _AccountBlock extends StatelessWidget {
  const _AccountBlock(this.account);

  final Account account;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<CloudSync>();
    const white = TextStyle(color: Colors.white, fontSize: 17, height: 1.4);
    return Container(
      color: Accent.leaf.color,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: account.signedIn
            ? [
                Text(
                  account.email ?? 'Signed in',
                  style: display(21, weight: FontWeight.w600, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(switch (sync.state) {
                        SyncState.working => 'Syncing…',
                        SyncState.failed => 'Can’t sync. Changes are saved on this phone.',
                        SyncState.upToDate => 'Recipes backed up',
                        SyncState.idle => 'Not synced yet',
                      }, style: white),
                    ),
                    if (sync.state != SyncState.working)
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        onPressed: sync.sync,
                        child: Text(sync.state == SyncState.failed ? 'Try again' : 'Sync now'),
                      ),
                  ],
                ),
              ]
            : [
                const Text(
                  'Sign in to back up your recipes and use them on other phones. Recipes from the old version come back too.',
                  style: white,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: ink,
                    disabledBackgroundColor: Colors.white24,
                    disabledForegroundColor: Colors.white70,
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: account.available
                      ? () => Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            fullscreenDialog: true,
                            builder: (_) => const SignInPage(),
                          ),
                        )
                      : null,
                  child: const Text('Sign in'),
                ),
              ],
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.values,
    required this.value,
    required this.name,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final String Function(T) name;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<T>(
      showSelectedIcon: false,
      segments: [
        for (final v in values)
          ButtonSegment(
            value: v,
            label: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(name(v), maxLines: 1),
            ),
          ),
      ],
      selected: {value},
      onSelectionChanged: (s) {
        tap();
        onChanged(s.single);
      },
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.label, this.onTap, {this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? context.colors.error : context.colors.onSurface;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label, style: TextStyle(fontSize: 17, color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
