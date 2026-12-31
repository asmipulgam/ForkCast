import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../state/timeline.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import 'add_sheet.dart';

class PlanScreen extends ConsumerStatefulWidget {
  const PlanScreen({super.key});
  @override
  ConsumerState<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends ConsumerState<PlanScreen> {
  DateTime? _picked;

  /// Weekdays fill the width; on a weekend, start scrolled to the end.
  late final _strip = ScrollController(
      initialScrollOffset:
          azDay(ref.read(clockProvider).now()).weekday > 5 ? 200 : 0);

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.now();
    final today = azDay(now);
    final day = _picked ?? today;
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final classes = ref.watch(classesProvider);
    final activities = ref.watch(activitiesProvider);
    final goals = ref.watch(goalsProvider).value ?? const <Goal>[];
    final slots = ref.watch(freeTimeProvider(isoDay(day))).value ?? const <FreeSlot>[];
    final travel = ref.watch(briefingProvider).value?.travel;

    // Classes and activities are shown together or not at all, so a failed
    // half never looks like a free day.
    final both = classes.hasValue && activities.hasValue
        ? AsyncData((classes.value!, activities.value!))
        : classes.hasError || activities.hasError
            ? AsyncError<(List<ClassSession>, List<Activity>)>(
                classes.error ?? activities.error!, StackTrace.empty)
            : const AsyncLoading<(List<ClassSession>, List<Activity>)>();

    return PageList(
      onRefresh: () async {
        ref.invalidate(goalsProvider);
        ref.invalidate(freeTimeProvider);
        ref.invalidate(activitiesProvider);
        await ref.refresh(classesProvider.future).then((_) {}, onError: (_) {});
      },
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Semantics(header: true, child: Text('Plan', style: display(31))),
          IconButton(
            tooltip: 'Add to your plan',
            onPressed: () => showAddSheet(context, day),
            style: IconButton.styleFrom(
                backgroundColor: C.maroon, fixedSize: const Size.square(48)),
            icon: const Icon(LucideIcons.plus, color: Colors.white, size: 22),
          ),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            controller: _strip,
            child: Row(children: [
              for (var i = 0; i < 7; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                _DayChip(
                  monday.add(Duration(days: i)),
                  width: (box.maxWidth - 24) / 5,
                  selected: monday.add(Duration(days: i)) == day,
                  onTap: () => setState(() => _picked = monday.add(Duration(days: i))),
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        for (final g in goals)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _GoalCard(g, now)),
        Loadable(
          both,
          onRetry: () {
            ref.invalidate(classesProvider);
            ref.invalidate(activitiesProvider);
          },
          builder: (data) {
            final entries = buildTimeline(day, data.$1, data.$2, slots);
            if (entries.isEmpty) {
              return TineBubble.rich(const [
                TextSpan(text: 'Nothing planned. Tap the plus to add a class, an activity or a goal.')
              ]);
            }
            return Column(children: [
              for (final e in entries)
                _Row(e, day,
                    goals: goals,
                    leaveBy: day == today &&
                            travel != null &&
                            travel.course == e.session?.course &&
                            travel.startsAt == e.start
                        ? travel.leaveBy
                        : null),
            ]);
          },
        ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.day, {required this.width, required this.selected, required this.onTap});
  final DateTime day;
  final double width;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final noon = fromAz(day.year, day.month, day.day, 12);
    return Semantics(
      label: '${weekdayLong(noon)} ${day.day}',
      selected: selected,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Panel(
          color: selected ? C.ink : Colors.white,
          border: selected ? C.ink : C.line,
          radius: 17,
          padding: const EdgeInsets.symmetric(vertical: 8),
          onTap: onTap,
          child: Column(children: [
            Text(weekdayShort(noon),
                style: text(13, color: selected ? C.onInkMuted : C.muted, weight: 700)),
            Text('${day.day}', style: display(18, color: selected ? C.gold : C.ink)),
          ]),
        ),
      ),
    );
  }
}

String _capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _GoalCard extends ConsumerWidget {
  const _GoalCard(this.g, this.now);
  final Goal g;
  final DateTime now;

  String get _status {
    if (g.done >= g.perWeek) return 'Goal reached. Nice work!';
    final n = g.nextAt;
    if (n == null || n.isBefore(now)) return 'Add a time below and I\'ll keep count.';
    final when = switch (azDaysBetween(now, n)) {
      0 => toAz(n).hour >= 17 ? 'tonight' : 'today',
      1 => 'tomorrow',
      _ => weekdayLong(n),
    };
    return "You're on track. Next one $when at ${bareHour(n)}.";
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Panel(
        border: C.line,
        padding: const EdgeInsets.fromLTRB(17, 14, 15, 14),
        onTap: () => _confirmRemove(context, 'Remove this goal?',
            'Your scheduled times stay in your plan.', () => ref.read(actionsProvider).removeGoal(g.id)),
        child: Row(children: [
          SizedBox.square(
            dimension: 52,
            child: Stack(fit: StackFit.expand, children: [
              Padding(
                padding: const EdgeInsets.all(4),
                child: CircularProgressIndicator(
                    value: (g.done / g.perWeek).clamp(0, 1),
                    strokeWidth: 8,
                    strokeCap: StrokeCap.round,
                    color: C.green,
                    backgroundColor: C.track),
              ),
              Center(
                  child: Text('${g.done}/${g.perWeek}',
                      textScaler: TextScaler.noScaling,
                      semanticsLabel: '${g.done} of ${g.perWeek} done',
                      style: display(14))),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${_capital(g.category)} goal: ${g.perWeek} ${g.perWeek == 1 ? 'time' : 'times'} this week',
                  style: text(15.5, weight: 800, height: 1.3)),
              const SizedBox(height: 2),
              Text(_status, style: text(13.5, color: C.muted, weight: 600)),
            ]),
          ),
        ]),
      );
}

class _Row extends ConsumerWidget {
  const _Row(this.e, this.day, {required this.goals, this.leaveBy});
  final PlanEntry e;
  final DateTime day;
  final List<Goal> goals;
  final DateTime? leaveBy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = e.activity;
    final isGoal = a != null && goals.any((g) => g.category == a.category);
    final (dot, card) = switch (e) {
      _ when e.session != null => (C.maroon, _classCard(context, ref)),
      _ when e.slot != null => (C.gold, _slotCard(context, ref)),
      _ => (isGoal ? C.green : const Color(0xFFD9A406), _activityCard(context, ref, a!, isGoal)),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Grows with the font size so the time stays on one line.
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(44),
          child: Padding(
            padding: const EdgeInsets.only(top: 11),
            child: Text(clock(e.start),
                textAlign: TextAlign.right,
                semanticsLabel: clockAmPm(e.start),
                style: text(14.5, color: C.muted, weight: 800)),
          ),
        ),
        Container(
            width: 8, height: 8,
            margin: const EdgeInsets.fromLTRB(13, 17, 13, 0),
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        Expanded(child: card),
      ]),
    );
  }

  Widget _card(
          {required Color color, Color? border, VoidCallback? onTap,
          required String title, String? place, String? sub, Color subColor = C.muted}) =>
      Panel(
        color: color,
        border: border,
        radius: 19,
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 11),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(style: text(15, height: 1.3), children: [
            TextSpan(text: title, style: text(15, weight: 800, height: 1.3)),
            if (place != null && place.isNotEmpty) TextSpan(text: ' · $place'),
          ])),
          if (sub != null) Text(sub, style: text(14, color: subColor, weight: 600, height: 1.3)),
        ]),
      );

  Widget _classCard(BuildContext context, WidgetRef ref) {
    final c = e.session!;
    return _card(
      color: C.blush,
      title: c.course,
      place: c.building,
      sub: 'Class until ${clock(e.end)}${leaveBy == null ? '' : ' · leave ${clock(leaveBy!)}'}',
      onTap: () => showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(c.course, style: display(22)),
                  const SizedBox(height: 4),
                  Text('${c.building} · ${c.rule.label} · ${clock(e.start)} to ${clock(e.end)}',
                      style: text(15, color: C.muted)),
                  const SizedBox(height: 18),
                  BigButton('Skip just ${weekdayLong(e.start)}', color: C.ink, onPressed: () {
                    Navigator.pop(sheet);
                    attempt(context, () => ref.read(actionsProvider).skipClass(c.id, day),
                        done: 'Skipped for that day only.');
                  }),
                  const SizedBox(height: 8),
                  PillButton('Remove class', fill: C.redFill, ink: C.redText, onPressed: () {
                    Navigator.pop(sheet);
                    _confirmRemove(context, 'Remove ${c.course}?', 'It will disappear from every week.',
                        () => ref.read(actionsProvider).removeClass(c.id));
                  }),
                ]),
          ),
        ),
      ),
    );
  }

  Widget _activityCard(BuildContext context, WidgetRef ref, Activity a, bool isGoal) {
    final sub = a.note ??
        [
          if (a.rule != null) a.rule!.label else 'Until ${clock(e.end)}',
          if (isGoal) 'counts toward goal',
        ].join(' · ');
    return _card(
      color: isGoal ? C.mint : Colors.white,
      border: isGoal ? null : C.line,
      title: a.title,
      place: a.place,
      sub: sub,
      subColor: isGoal ? C.greenText : C.muted,
      onTap: () => _confirmRemove(
          context,
          'Remove ${a.title}?',
          a.rule == null ? 'It will come off your plan.' : 'This removes every repeat.',
          () => ref.read(actionsProvider).removeActivity(a.id)),
    );
  }

  Widget _slotCard(BuildContext context, WidgetRef ref) {
    final s = e.slot!;
    final parts = [
      for (final i in s.ideas)
        i.eventId == null
            ? '${i.endsAt.difference(i.startsAt).inMinutes} min on ${i.title}'
            : '${i.title} at ${clock(i.startsAt)}',
    ];
    return Panel(
      color: C.butter,
      radius: 19,
      padding: const EdgeInsets.fromLTRB(16, 9, 12, 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Tine(size: 25),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(style: text(15, height: 1.3), children: [
              TextSpan(text: 'Free until ${bareHour(s.endsAt)}!', style: text(15, weight: 800, height: 1.3)),
              if (parts.isNotEmpty) TextSpan(text: ' ${parts.join(', then ')}?'),
            ])),
            if (parts.isNotEmpty)
              LinkText(parts.length == 2 ? 'Add both' : parts.length > 2 ? 'Add all' : 'Add it',
                  size: 15,
                  onTap: () => attempt(context, () => ref.read(actionsProvider).addIdeas(s.ideas),
                      done: 'Added to your plan.')),
          ]),
        ),
      ]),
    );
  }
}

Future<void> _confirmRemove(
    BuildContext context, String title, String body, Future<void> Function() remove) async {
  if (await confirm(context, title, body, action: 'Remove') && context.mounted) {
    await attempt(context, remove);
  }
}

Future<bool> confirm(BuildContext context, String title, String body, {required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          PillButton('Cancel', onPressed: () => Navigator.pop(d, false)),
          PillButton(action,
              fill: C.redFill, ink: C.redText, onPressed: () => Navigator.pop(d, true)),
        ],
      ),
    ) ??
    false;
