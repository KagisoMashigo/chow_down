import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/timers.dart';
import 'look.dart';
import 'parts.dart';

/// Every timer that's going, wherever you are in the app. Nothing when there are none.
class TimerBar extends StatelessWidget {
  const TimerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final timers = context.watch<Timers>();
    if (timers.all.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Colors.black,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (timers.mayBeLate)
            InkWell(
              onTap: timers.askToRingOnTime,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Icon(Icons.notifications_off_outlined, color: Colors.white, size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Timers may ring late when the app is closed. Tap to fix.',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [for (final t in timers.all) _TimerChip(t, timers)]),
          ),
        ],
      ),
    );
  }
}

class _TimerChip extends StatelessWidget {
  const _TimerChip(this.timer, this.timers);

  final KitchenTimer timer;
  final Timers timers;

  @override
  Widget build(BuildContext context) {
    final rang = timer.rang(timers.now);
    final accent = rang ? Accent.mango : const Accent(Color(0xFF2B2B2B), Colors.white);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: accent.color,
        borderRadius: corners,
        child: InkWell(
          borderRadius: corners,
          onTap: () => _open(context),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 48,
              maxWidth: MediaQuery.textScalerOf(context).scale(260),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    rang
                        ? Icons.notifications_active
                        : timer.paused
                        ? Icons.pause
                        : Icons.timer_outlined,
                    size: 20,
                    color: accent.on,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    rang ? 'Done' : clock(timer.remaining(timers.now)),
                    style: display(
                      20,
                      color: accent.on,
                    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      timer.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: accent.on, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => ChangeNotifierProvider.value(value: timers, child: _TimerSheet(timer.id)),
  );
}

class _TimerSheet extends StatelessWidget {
  const _TimerSheet(this.id);

  final int id;

  @override
  Widget build(BuildContext context) {
    final timers = context.watch<Timers>();
    final timer = timers.all.where((t) => t.id == id).firstOrNull;
    if (timer == null) return const SizedBox(height: 1);
    final rang = timer.rang(timers.now);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(timer.label, style: context.texts.bodyLarge!.copyWith(color: context.faint)),
            Text(
              rang ? 'Time’s up' : clock(timer.remaining(timers.now)),
              style: display(
                64,
                weight: FontWeight.w800,
              ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      tap();
                      timers.addMinute(id);
                    },
                    child: const Text('+1 min'),
                  ),
                ),
                const SizedBox(width: 10),
                if (!rang) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        tap();
                        timer.paused ? timers.resume(id) : timers.pause(id);
                      },
                      child: Text(timer.paused ? 'Resume' : 'Pause'),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      tap();
                      Navigator.pop(context);
                      timers.stop(id);
                    },
                    child: Text(rang ? 'Dismiss' : 'Stop'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
