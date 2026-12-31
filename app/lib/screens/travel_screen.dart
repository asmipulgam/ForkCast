import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> nudgeToLeave(BuildContext context, WidgetRef ref, Travel t) async {
  final ok = await ref.read(nudgeProvider).leaveAt(t.leaveBy,
      title: 'Time to leave for ${t.course}',
      body: 'Head to ${t.building}. Class starts at ${clock(t.startsAt)}.');
  if (!context.mounted) return;
  say(
      context,
      ok
          ? "I'll nudge you at ${clock(t.leaveBy)}."
          : kIsWeb
              ? 'Nudges only work in the phone app.'
              : 'Turn on notifications for ForkCast so I can nudge you.');
}

const _names = {'bike': 'Bike', 'bus': 'The bus', 'walk': 'Walking'};

/// "Bike wins today!" and the reason, for the speech bubble.
({String strong, String rest}) raceSummary(Travel t) {
  final best = t.best!;
  if (t.arrivesLate) {
    return (
      strong: '${_names[best.mode]} is fastest',
      rest: ' at ${best.minutes} minutes, but you\'ll be a little late.'
    );
  }
  final other = t.options
      .where((o) => o.mode != best.mode && o.minutes > best.minutes)
      .firstOrNull;
  return (
    strong: '${_names[best.mode]} wins today!',
    rest: other == null
        ? ' ${best.minutes} minutes door to door.'
        : " ${best.minutes} minutes, and you'll beat ${other.mode == 'walk' ? 'walking' : 'the ${other.mode}'} by ${other.minutes - best.minutes}."
  );
}

class TravelScreen extends ConsumerWidget {
  const TravelScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final travel = ref.watch(travelProvider);
    final now = ref.now();
    final t = travel.value;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageList(
              onRefresh: () => ref.refresh(travelProvider.future).then((_) {}, onError: (_) {}),
              children: [
                Align(
                    alignment: Alignment.centerLeft,
                    child: LinkText('Back to Today',
                        size: 15.5, underline: false, onTap: () => Navigator.pop(context))),
                const SizedBox(height: 6),
                Loadable(travel,
                    onRetry: () => ref.invalidate(travelProvider),
                    builder: (t) => t == null || t.best == null
                        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text('Race to class', style: display(29)),
                            const SizedBox(height: 16),
                            TineBubble.rich(const [
                              TextSpan(text: 'No more classes today. The rest of the day is yours!')
                            ]),
                          ])
                        : _Race(t, now)),
              ],
            ),
          ),
          if (t != null && now.isBefore(t.leaveBy))
            Padding(
              padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
              child: BigButton('Nudge me at ${clock(t.leaveBy)}',
                  color: C.ink, onPressed: () => nudgeToLeave(context, ref, t)),
            ),
        ]),
      ),
    );
  }
}

class _Race extends StatelessWidget {
  const _Race(this.t, this.now);
  final Travel t;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = raceSummary(t);
    final slowest = t.options.last.minutes;
    final bus = t.options.where((o) => o.mode == 'bus').firstOrNull;
    final notes = [
      if (t.best!.mode == 'bike' && t.parkingMinutes > 0)
        'Includes ${t.parkingMinutes} minutes to lock your bike.',
      if (bus?.departsAt != null && now.isBefore(bus!.departsAt!))
        'The ${bus.route} bus ${bus.live ? 'leaves' : 'is scheduled to leave'} at ${clock(bus.departsAt!)}'
            '${t.best!.mode == 'bus' ? '' : " if you'd rather ride"}.',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${t.course} · ${t.building} · starts ${clock(t.startsAt)}',
          style: text(14.5, color: C.muted, weight: 800)),
      const SizedBox(height: 4),
      Semantics(header: true, child: Text('Race to class', style: display(29))),
      const SizedBox(height: 14),
      TineBubble.rich([bold(s.strong), TextSpan(text: s.rest)]),
      const SizedBox(height: 14),
      Panel(
        border: C.line,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        child: Column(children: [
          for (final (i, o) in t.options.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
              child: _Lane(o, best: o == t.best, fraction: o.minutes / slowest),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      Panel(
        color: C.maroon,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Overline('Your plan'),
          const SizedBox(height: 6),
          Text(now.isBefore(t.leaveBy) ? 'Leave by ${clock(t.leaveBy)}' : 'Leave now!',
              style: display(27, color: Colors.white)),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(notes.join(' '), style: text(14.5, color: const Color(0xFFFBE9EF))),
          ],
        ]),
      ),
      if (t.temperatureF != null && t.temperatureF! >= 90) ...[
        const SizedBox(height: 14),
        Panel(
          color: C.butter,
          padding: const EdgeInsets.fromLTRB(17, 12, 17, 12),
          child: Row(children: [
            const Icon(LucideIcons.sun, color: C.brown, size: 27),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                  t.temperatureF! >= 105
                      ? "It's ${t.temperatureF}°F, so I'm skipping long walks for you. Grab your water bottle."
                      : "It's ${t.temperatureF}°F. Grab your water bottle. Above 105°F I'll skip long walks for you.",
                  style: text(14.5)),
            ),
          ]),
        ),
      ],
    ]);
  }
}

class _Lane extends StatelessWidget {
  const _Lane(this.o, {required this.best, required this.fraction});
  final TravelOption o;
  final bool best;
  final double fraction;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${{'bike': 'Bike', 'bus': 'Bus', 'walk': 'Walk'}[o.mode] ?? o.mode}, ${o.minutes} minutes'
            '${best ? ', recommended' : ''}',
        excludeSemantics: true,
        child: Row(children: [
          Container(
            width: 47,
            height: 47,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: best ? C.maroon : Colors.white,
                border: Border.all(color: best ? C.maroon : C.line, width: 1.5)),
            child: Icon(
                switch (o.mode) {
                  'bike' => LucideIcons.bike,
                  'bus' => LucideIcons.busFront,
                  _ => Icons.directions_walk,
                },
                size: 22,
                color: best ? Colors.white : C.ink),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                // Never so short that the label can't fit.
                widthFactor: fraction.clamp(.36, 1),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      color: best ? C.maroon : o.mode == 'bus' ? C.butter : C.track,
                      borderRadius: BorderRadius.circular(18)),
                  child: FittedBox(
                    child: Text('${o.minutes} min',
                        style: display(17, color: best ? Colors.white : C.ink)),
                  ),
                ),
              ),
            ),
          ),
        ]),
      );
}
