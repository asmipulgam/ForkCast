import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/dining_story.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';
import 'travel_screen.dart';

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final briefing = ref.watch(briefingProvider);
    final dining = ref.watch(diningProvider).value;
    final streak = ref.watch(progressProvider).value?.streakDays;
    final later = ref.watch(laterProvider);
    final now = ref.now();
    final hour = toAz(now).hour;
    final b = briefing.value;

    final bigText = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    final streakPill = streak == null || streak == 0
        ? null
        : Semantics(
              label: '$streak day streak',
              button: true,
              excludeSemantics: true,
              onTap: () => ref.read(tabProvider.notifier).go(AppTab.quests),
              child: Panel(
                border: C.line,
                radius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                onTap: () => ref.read(tabProvider.notifier).go(AppTab.quests),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Flame(),
                  const SizedBox(width: 7),
                  Text('$streak ${streak == 1 ? 'day' : 'days'}', style: text(13.5, weight: 800)),
                ]),
              ),
            );

    return PageList(
      onRefresh: () async {
        ref.invalidate(diningProvider);
        ref.invalidate(progressProvider);
        await ref.refresh(briefingProvider.future).then((_) {}, onError: (_) {});
      },
      children: [
        Row(children: [
          const Padding(padding: EdgeInsets.only(left: 4, right: 14), child: Tine(size: 39)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                header: true,
                child: Text(
                    hour < 12 ? 'Morning!' : hour < 17 ? 'Afternoon!' : 'Evening!',
                    style: display(25)),
              ),
              Text(
                  '${headerDate(now)}${b?.temperatureF == null ? '' : ' · ${b!.temperatureF}°F and ${b.weather}'}',
                  style: text(13.5, color: C.muted, weight: 600, height: 1.3)),
            ]),
          ),
          if (!bigText) ?streakPill,
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                fixedSize: const Size.square(44),
                side: const BorderSide(color: C.line, width: 1.5)),
            icon: const Icon(LucideIcons.sun, size: 19, color: C.ink),
          ),
        ]),
        if (bigText && streakPill != null)
          Align(
              alignment: Alignment.centerLeft,
              child: Padding(padding: const EdgeInsets.only(top: 8), child: streakPill)),
        const SizedBox(height: 14),
        Loadable(
          briefing,
          onRetry: () => ref.invalidate(briefingProvider),
          builder: (b) {
            // The class card goes away once the class has started.
            final travel = b.travel != null && now.isBefore(b.travel!.startsAt) ? b.travel : null;
            final quest = b.quest != null && !later.contains(b.quest!.title) ? b.quest : null;
            final cards = <Widget Function(int)>[
              if (travel != null) (n) => _ClassCard(n, travel, now),
              if (usualHasNews(dining?.usual)) (n) => _LunchCard(n, dining!, now),
              if (quest != null) (n) => _QuestCard(n, quest, now),
            ];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: ColoredBox(
                  color: C.sun,
                  child: CustomPaint(
                    painter: HorizonPainter(),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 84),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 130, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          heightFactor: 1,
                          child: Text(
                              switch (cards.length) {
                                0 => "Nothing needs you right now. Enjoy your day!",
                                1 => "Just one thing today. You've got this!",
                                final n => "Here's your day in $n things. You've got this!",
                              },
                              style: text(15.5, weight: 800, height: 1.3)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              for (final (i, card) in cards.indexed)
                Padding(padding: const EdgeInsets.only(top: 12), child: card(i + 1)),
            ]);
          },
        ),
      ],
    );
  }
}

class _ClassCard extends ConsumerWidget {
  const _ClassCard(this.n, this.t, this.now);
  final int n;
  final Travel t;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final best = t.best;
    final verb = switch (best?.mode) { 'bike' => 'Bike', 'bus' => 'Bus', _ => 'Walk' };
    final go = !now.isBefore(t.leaveBy);
    return Panel(
      color: C.maroon,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Overline('$n · Get to class'),
        const SizedBox(height: 5),
        Text(go ? 'Leave now!' : 'Leave by ${clock(t.leaveBy)}',
            style: display(32, color: Colors.white)),
        const SizedBox(height: 3),
        Text(
            '${best == null ? '' : '$verb ${best.minutes} min to '}${t.course} at ${t.building}.'
            '${t.arrivesLate ? " You'll be a little late." : ''}',
            style: text(15.5, color: Colors.white)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          PillButton('Show my route',
              fill: C.gold,
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => const TravelScreen()))),
          if (!go)
            PillButton('Remind me',
                fill: C.maroon,
                ink: Colors.white,
                outline: C.onInkMuted,
                onPressed: () => nudgeToLeave(context, ref, t)),
        ]),
      ]),
    );
  }
}

class _LunchCard extends ConsumerWidget {
  const _LunchCard(this.n, this.info, this.now);
  final int n;
  final DiningInfo info;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = lunchHeadsUp(info, now);
    return Panel(
      color: C.butter,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Overline('$n · ${toAz(now).hour < 15 ? 'Lunch' : 'Dining'} heads-up', color: C.brown),
        const SizedBox(height: 4),
        Text.rich(TextSpan(style: text(16.5), children: [
          TextSpan(text: s.headline, style: text(16.5, weight: 800)),
          TextSpan(text: ' ${s.rest}'),
        ])),
        const SizedBox(height: 8),
        PillButton('See other halls',
            fill: C.ink,
            ink: Colors.white,
            onPressed: () => ref.read(tabProvider.notifier).go(AppTab.eat)),
      ]),
    );
  }
}

class _QuestCard extends ConsumerWidget {
  const _QuestCard(this.n, this.q, this.now);
  final int n;
  final QuestIdea q;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = azDaysBetween(now, q.dueAt);
    final due = switch (days) { 0 => 'today', 1 => 'tomorrow', _ => weekdayLong(q.dueAt) };
    return Panel(
      border: C.line,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Overline('$n · Quest alert', color: C.maroon),
        const SizedBox(height: 4),
        Text.rich(TextSpan(style: text(16.5), children: [
          TextSpan(text: '${q.title} is due $due.', style: text(16.5, weight: 800)),
          TextSpan(
              text: ' Start with ${q.minutes} minutes at ${shortHour(q.startAt)} and earn early-bird XP?'),
        ])),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          PillButton('Plan it',
              fill: C.maroon,
              ink: Colors.white,
              onPressed: () => attempt(
                  context,
                  () => ref.read(actionsProvider).planStudy(
                      q.title, q.startAt, q.startAt.add(Duration(minutes: q.minutes))),
                  done: 'Added to your plan at ${shortHour(q.startAt)}.')),
          PillButton('Later',
              outline: C.line,
              onPressed: () => ref.read(laterProvider.notifier).add(q.title)),
        ]),
      ]),
    );
  }
}
