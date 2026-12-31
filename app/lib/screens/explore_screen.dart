import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});
  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String? _topId;
  bool _busy = false;

  Future<void> _do(Future<void> Function() f, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    await attempt(context, f, done: done);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(eventsProvider);
    final now = ref.now();
    final act = ref.read(actionsProvider);
    return PageList(
      onRefresh: () => ref.refresh(eventsProvider.future).then((_) {}, onError: (_) {}),
      children: [
        const SizedBox(height: 10),
        Semantics(header: true, child: Text('Explore', style: display(31))),
        const SizedBox(height: 2),
        Text('Side quests that fit your free time', style: text(14.5, color: C.muted, weight: 600)),
        const SizedBox(height: 14),
        Loadable(
          events,
          onRetry: () => ref.invalidate(eventsProvider),
          builder: (all) {
            final list = all.where((e) => e.endsAt.isAfter(now)).toList();
            if (list.isEmpty) {
              return TineBubble.rich(const [
                TextSpan(text: "That's every side quest for now. I'll look for more that fit your free time.")
              ]);
            }
            final top = list.where((e) => e.id == _topId).firstOrNull ?? list.first;
            final rest = list.where((e) => e != top).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Deck(
                behind: rest.length.clamp(0, 2),
                child: _EventCard(
                  top, now,
                  busy: _busy,
                  onDismiss: () => _do(() => act.eventFeedback(top.id, 'dismiss'),
                      "Okay, I'll show fewer like that."),
                  onAdd: () => _do(() => act.addEvent(top.id), '${top.title} is on your plan.'),
                  onLike: () => _do(() => act.eventFeedback(top.id, 'like'),
                      "Noted! I'll find more like that."),
                ),
              ),
              if (rest.isNotEmpty) ...[
                const SectionTitle('Up next'),
                for (final e in rest)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Panel(
                      border: C.line,
                      radius: 19,
                      padding: const EdgeInsets.fromLTRB(15, 11, 15, 12),
                      onTap: () => setState(() => _topId = e.id),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.title, style: text(15, weight: 800, height: 1.3)),
                            Text(
                                '${weekdayShort(e.startsAt)} ${clockAmPm(e.startsAt)}'
                                '${e.goal != null ? ' · counts toward ${e.goal}' : e.interest != null ? ' · you love ${e.interest}' : ''}',
                                style: text(14, color: C.muted, weight: 600, height: 1.3)),
                          ]),
                        ),
                        if (e.tag != null)
                          Tag(e.tag!,
                              fill: e.goal != null ? C.mint : C.blush,
                              ink: e.goal != null ? C.greenText : C.maroonDeep),
                      ]),
                    ),
                  ),
              ],
            ]);
          },
        ),
      ],
    );
  }
}

/// Colored edges peeking out from behind the top card.
class _Deck extends StatelessWidget {
  const _Deck({required this.behind, required this.child});
  final int behind;
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(children: [
        for (var i = behind; i > 0; i--)
          Positioned(
            top: (behind - i) * 11.0,
            left: 12.0 * i,
            right: 12.0 * i,
            height: 80,
            child: DecoratedBox(
                decoration: BoxDecoration(
                    color: i == 1 ? C.sun : C.pink,
                    borderRadius: BorderRadius.circular(28))),
          ),
        Padding(padding: EdgeInsets.only(top: behind * 11.0), child: child),
      ]);
}

class _EventCard extends StatelessWidget {
  const _EventCard(this.e, this.now,
      {required this.busy, required this.onDismiss, required this.onAdd, required this.onLike});
  final CampusEvent e;
  final DateTime now;
  final bool busy;
  final VoidCallback onDismiss, onAdd, onLike;

  @override
  Widget build(BuildContext context) {
    final day = switch (azDaysBetween(now, e.startsAt)) {
      0 => 'Today', 1 => 'Tomorrow', _ => headerDate(e.startsAt),
    };
    final why = [
      if (e.goal != null) 'Counts toward ${e.goal}' else if (e.interest != null) 'You love ${e.interest}',
      if (e.freeFrom != null && e.freeTo != null)
        "You're free ${bareHour(e.freeFrom!)} to ${bareHour(e.freeTo!)}",
      if (e.walkMinutes != null) '${e.walkMinutes} min walk',
    ];
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28), side: const BorderSide(color: C.ink, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 133,
          child: Stack(fit: StackFit.expand, children: [
            EventArt(e.interest),
            Align(
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.fromLTRB(15, 13, 15, 0),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                    color: C.gold, borderRadius: BorderRadius.circular(14)),
                child: Text(
                    '$day · ${clock(e.startsAt)} to ${clock(e.endsAt)}'.toUpperCase(),
                    style: text(12.5, weight: 800)),
              ),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(17, 17, 17, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, style: display(23.5)),
            const SizedBox(height: 9),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final w in why) Tag(w, fill: C.blush, ink: C.maroonDeep),
            ]),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _round('Not for me', LucideIcons.x, 64, onDismiss),
              const Flexible(child: SizedBox(width: 28)),
              _round('Add to my plan', LucideIcons.plus, 76, onAdd, filled: true),
              const Flexible(child: SizedBox(width: 28)),
              _round('More like this', LucideIcons.bookmark, 64, onLike),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _round(String label, IconData icon, double size, VoidCallback f, {bool filled = false}) =>
      IconButton(
        tooltip: label,
        onPressed: busy ? null : f,
        icon: Icon(icon, size: filled ? 27 : 23),
        style: IconButton.styleFrom(
          fixedSize: Size.square(size),
          backgroundColor: filled ? C.maroon : Colors.white,
          foregroundColor: filled ? Colors.white : C.ink,
          disabledBackgroundColor: filled ? C.maroon : Colors.white,
          disabledForegroundColor: filled ? C.pink : C.muted,
          side: filled ? null : const BorderSide(color: C.ink, width: 2),
        ),
      );
}
