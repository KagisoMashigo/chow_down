import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'look.dart';

/// The original block: CHOW over DOWN, in a white frame. It opens along the middle.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 64, this.open = 0, this.frame = true});

  final double size;

  /// How wide the mouth is: 0 is shut, 1 is wide open.
  final double open;
  final bool frame;

  @override
  Widget build(BuildContext context) {
    final line = size * .025;
    Widget half(String word, {required bool top}) => Transform.rotate(
      angle: (top ? -1 : 1) * open * .2,
      alignment: top ? Alignment.bottomLeft : Alignment.topLeft,
      child: Container(
        width: size,
        height: size / 2,
        alignment: top ? const Alignment(0, .62) : const Alignment(0, -.62),
        decoration: BoxDecoration(
          color: Colors.black,
          border: frame
              ? Border(
                  top: top ? BorderSide(color: Colors.white, width: line) : BorderSide.none,
                  bottom: top ? BorderSide.none : BorderSide(color: Colors.white, width: line),
                  left: BorderSide(color: Colors.white, width: line),
                  right: BorderSide(color: Colors.white, width: line),
                )
              : null,
        ),
        child: Text(
          word,
          softWrap: false,
          overflow: TextOverflow.visible,
          textScaler: TextScaler.noScaling,
          style: display(
            size * .275,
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
