import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/shopping_list.dart';
import '../sync/cloud_sync.dart';
import '../ui/look.dart';
import '../ui/parts.dart';
import '../ui/timer_bar.dart';
import 'add_page.dart';
import 'cookbook_page.dart';
import 'discover_page.dart';
import 'shopping_page.dart';
import 'you_page.dart';

const _platform = MethodChannel('chow_down/platform');

/// The four parts of the app, with adding a recipe always in the middle.
class Shell extends StatefulWidget {
  const Shell({super.key, this.tab = 0});

  final int tab;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> with WidgetsBindingObserver {
  late int _tab = widget.tab;
  late final _visited = {_tab};

  /// One each, so going to the top of a tab leaves the others where they were.
  final _scrolls = [for (var i = 0; i < 4; i++) ScrollController()];

  void go(int tab) => setState(() {
    _tab = tab;
    _visited.add(tab);
  });

  void _toTop() {
    final scroll = _scrolls[_tab];
    if (!scroll.hasClients) return;
    context.still
        ? scroll.jumpTo(0)
        : scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
          );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _platform.setMethodCallHandler((call) async {
      if (call.method == 'shared') _addShared(call.arguments);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        _addShared(await _platform.invokeMethod<Object>('takeShared'));
      } on MissingPluginException {
        // Only on a phone.
      }
    });
  }

  @override
  void dispose() {
    for (final s in _scrolls) {
      s.dispose();
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<CloudSync>().refresh();
  }

  /// What another app shared: text, or a copy of a file.
  void _addShared(Object? shared) {
    if (!mounted) return;
    switch (shared) {
      case final String text:
        openAdd(context, text: text);
      case {'path': final String path, 'name': final String name}:
        openAdd(context, file: (path: path, name: name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = context.select<ShoppingList, int>((l) => l.left);
    Widget item(int tab, IconData icon, IconData on, String label, {int badge = 0}) => _NavItem(
      icon: _tab == tab ? on : icon,
      label: label,
      selected: _tab == tab,
      badge: badge,
      onTap: () {
        tap();
        _tab == tab ? _toTop() : go(tab);
      },
    );
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) go(0);
      },
      // A tap on the iPhone's status bar goes to the top of the open tab.
      child: PrimaryScrollController(
        controller: _scrolls[_tab],
        child: Scaffold(
          body: IndexedStack(
            index: _tab,
            children: [
              for (final (i, page) in const [
                CookbookPage(),
                DiscoverPage(),
                ShoppingPage(),
                YouPage(),
              ].indexed)
                _visited.contains(i)
                    ? TickerMode(
                        enabled: i == _tab,
                        child: PrimaryScrollController(controller: _scrolls[i], child: page),
                      )
                    : const SizedBox(),
            ],
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TimerBar(),
              Material(
                color: Colors.black,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        item(0, Icons.menu_book_outlined, Icons.menu_book, 'Cookbook'),
                        item(1, Icons.explore_outlined, Icons.explore, 'Discover'),
                        Expanded(
                          child: Center(
                            child: Semantics(
                              button: true,
                              label: 'Add a recipe',
                              child: Material(
                                color: Accent.raspberry.color,
                                borderRadius: corners,
                                child: InkWell(
                                  borderRadius: corners,
                                  onTap: () {
                                    tap();
                                    openAdd(context);
                                  },
                                  child: const SizedBox(
                                    width: 52,
                                    height: 48,
                                    child: Icon(Icons.add, color: Colors.white, size: 30),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        item(
                          2,
                          Icons.shopping_basket_outlined,
                          Icons.shopping_basket,
                          'Shopping',
                          badge: left,
                        ),
                        item(3, Icons.person_outline, Icons.person, 'You'),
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

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.badge,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final int badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : const Color(0xFFA5A5A5);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: badge > 0 ? '$label, $badge to buy' : label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                isLabelVisible: badge > 0,
                label: Text('$badge'),
                backgroundColor: Accent.sorbet.color,
                textColor: ink,
                child: Icon(icon, color: color, size: 25),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.25),
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
