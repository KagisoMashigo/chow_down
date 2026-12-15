import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// The app icon: CHOW over DOWN, white on black. It opens along the middle.
/// The sizes match `block` in tools/make_icons.py, which draws the icon itself.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 64, this.open = 0});

  final double size;

  /// How wide the mouth is: 0 is shut, 1 is wide open.
  final double open;

  @override
  Widget build(BuildContext context) {
    Widget half(String word, {required bool top}) => Transform.rotate(
      angle: (top ? -1 : 1) * open * .2,
      alignment: top ? Alignment.bottomLeft : Alignment.topLeft,
      child: Container(
        width: size,
        height: size / 2,
        alignment: Alignment(0, top ? 1.153 : -.937),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: top
              ? const BorderRadius.vertical(top: corner)
              : const BorderRadius.vertical(bottom: corner),
        ),
        child: Text(
          word,
          softWrap: false,
          overflow: TextOverflow.visible,
          textScaler: TextScaler.noScaling,
          style: display(
            size * .2455,
            weight: FontWeight.w800,
            color: Colors.white,
            height: 1,
          ).copyWith(letterSpacing: 0),
        ),
      ),
    );
    return Semantics(
      label: 'Chow Down',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Column(children: [half('CHOW', top: true), half('DOWN', top: false)]),
      ),
    );
  }
}

/// Chewing on it. Used wherever there's a wait.
class ChompingLogo extends StatefulWidget {
  const ChompingLogo({super.key, this.size = 96});

  final double size;

  @override
  State<ChompingLogo> createState() => _ChompingLogoState();
}

class _ChompingLogoState extends State<ChompingLogo> with SingleTickerProviderStateMixin {
  late final _chew = AnimationController(vsync: this, duration: const Duration(milliseconds: 620));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.still ? _chew.stop() : _chew.repeat();
  }

  @override
  void dispose() {
    _chew.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _chew,
    builder: (context, _) =>
        Logo(size: widget.size, open: context.still ? 0 : pow(sin(_chew.value * pi), 2).toDouble()),
  );
}
