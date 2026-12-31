import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';
import 'settings_screen.dart';

class QuestsScreen extends ConsumerWidget {
  const QuestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deadlines = ref.watch(deadlinesProvider);
    final progress = ref.watch(progressProvider).value;
    final connected = ref.watch(authProvider.select((a) => a.value?.canvasConnected ?? false));
    final now = ref.now();
    return PageList(
      onRefresh: () async {
        ref.invalidate(progressProvider);
        await ref.refresh(deadlinesProvider.future).then((_) {}, onError: (_) {});
      },
      children: [
        const SizedBox(height: 10),
        Semantics(header: true, child: Text('Quests', style: display(31))),
        const SizedBox(height: 12),
        if (progress != null) ...[
          _LevelCard(progress),
          const SizedBox(height: 10),
          _Badges(progress.badges),
          const SizedBox(height: 11),
        ],
        Loadable(
          deadlines,
          onRetry: () => ref.invalidate(deadlinesProvider),
          builder: (all) {
            final open = all.where((d) => !d.done).toList()
              ..sort((a, b) => a.isBoss != b.isBoss ? (a.isBoss ? -1 : 1) : a.dueAt.compareTo(b.dueAt));
            final past = open.where((d) => d.dueAt.isBefore(now)).toList();
            final next = open.where((d) => !d.dueAt.isBefore(now)).toList();
            final done = all.where((d) => d.done).toList();
            final boss = next.where((d) => d.isBoss).firstOrNull;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (!connected)
                Panel(
                  color: C.butter,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Connect Canvas and your deadlines will show up here by themselves.',
                        style: text(15.5, weight: 700)),
                    const SizedBox(height: 6),
                    PillButton('Connect Canvas',
                        fill: C.ink, ink: Colors.white, onPressed: () => showCanvasSheet(context)),
                  ]),
                )
              else if (boss != null)
                TineBubble.rich([
                  TextSpan(text: "${boss.shortTitle} is this week's "),
                  bold('boss quest'),
                  TextSpan(
                      text: boss.doubleXpToday ? '. Start today for double XP!' : '. A small start today helps!'),
                ])
              else if (open.isEmpty)
                TineBubble.rich(const [TextSpan(text: 'No quests left this week. Go enjoy campus!')]),
              if (past.isNotEmpty) ...[
                const SectionTitle('Past due'),
                for (final d in past) _QuestTile(d, now),
              ],
              if (next.isNotEmpty) ...[
                const SectionTitle('This week'),
                for (final d in next) _QuestTile(d, now),
              ],
              if (done.isNotEmpty) ...[
                const SectionTitle('Completed'),
                for (final d in done) _QuestTile(d, now),
              ],
            ]);
          },
        ),
      ],
    );
  }
}

class _LevelCard extends StatelessWidget {
  const _LevelCard(this.p);
  final Progress p;
  @override
  Widget build(BuildContext context) => Panel(
        color: C.ink,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text('Level ${p.level} · ${p.levelName}',
                    style: text(15, color: Colors.white, weight: 800))),
            Text('${p.xp} / ${p.nextLevelXp} XP', style: text(15, color: C.gold, weight: 800)),
          ]),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
                value: (p.xp / p.nextLevelXp).clamp(0, 1),
                minHeight: 12,
                color: C.gold,
                backgroundColor: C.inkSoft,
                semanticsLabel: 'Progress to the next level'),
          ),
          const SizedBox(height: 8),
          Text(
              'Finish quests early to earn XP'
              '${p.streakDays > 0 ? ' and keep your ${p.streakDays}-day streak' : ''}.',
              style: text(13.5, color: C.onInkMuted, height: 1.3)),
        ]),
      );
}

class _Badges extends StatelessWidget {
  const _Badges(this.badges);
  final List<QuestBadge> badges;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, b) in badges.take(4).indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                label: b.earned ? '${b.name} badge, earned' : 'Badge not earned yet',
                excludeSemantics: true,
                child: CustomPaint(
                  foregroundPainter: b.earned ? null : DashedBorderPainter(),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(5, 10, 5, 10),
                    decoration: BoxDecoration(
                        color: b.earned ? Colors.white : C.faded,
                        borderRadius: BorderRadius.circular(18),
                        border: b.earned ? Border.all(color: C.line, width: 1.5) : null),
                    child: Column(children: [
                      BadgeArt(b.earned ? b.key : 'locked'),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown, // Shrink rather than split a word.
                        child: Text(b.name.contains(' ') && b.name.length > 10
                                ? b.name.replaceFirst(' ', '\n')
                                : b.name,
                            textAlign: TextAlign.center,
                            style: text(12.5,
                                weight: 800, height: 1.25, color: b.earned ? C.ink : C.muted)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ],
        ]),
      );
}

class _QuestTile extends ConsumerStatefulWidget {
  const _QuestTile(this.d, this.now);
  final Deadline d;
  final DateTime now;
  @override
  ConsumerState<_QuestTile> createState() => _QuestTileState();
}

class _QuestTileState extends ConsumerState<_QuestTile> {
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    final d = widget.d;
    setState(() => _busy = true);
    await attempt(context, () => ref.read(actionsProvider).setDone(d, !d.done),
        done: d.done ? '${d.shortTitle} is back on your list.' : 'Quest complete! No more reminders for this one.');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.d;
    final days = azDaysBetween(widget.now, d.dueAt);
    final left = d.dueAt.isBefore(widget.now)
        ? 'past due'
        : switch (days) { 0 => 'today', 1 => 'tomorrow', _ => '$days days' };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MergeSemantics(
        child: Semantics(
          checked: d.done,
          child: Panel(
            onTap: _busy ? null : _toggle,
            radius: 20,
            color: d.done ? C.mint : Colors.white,
            border: d.done ? C.mintLine : d.isBoss ? C.maroon : C.line,
            borderWidth: d.isBoss && !d.done ? 2.5 : 1.5,
            padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: d.done ? 35 : 30,
                height: d.done ? 35 : 30,
                decoration: BoxDecoration(
                    color: d.done ? C.green : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: d.done ? null : Border.all(color: C.ink, width: 2.5)),
                child: d.done ? const Icon(LucideIcons.check, color: Colors.white, size: 18) : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.title, style: text(16, weight: 800, height: 1.3)),
                  Text(
                      d.done
                          ? d.finishedLabel
                          : '${d.course} · ${weekdayShort(d.dueAt)} ${clockAmPm(d.dueAt)} · $left',
                      style: text(13.5,
                          color: d.done ? C.greenText : left == 'past due' ? C.redText : C.muted,
                          weight: 600)),
                ]),
              ),
              if (d.xp != null) ...[
                const SizedBox(width: 8),
                Tag('+${d.xp} XP',
                    fill: d.done ? C.green : C.butter, ink: d.done ? Colors.white : C.brownText),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
