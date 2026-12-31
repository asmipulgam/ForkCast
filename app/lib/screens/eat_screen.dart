import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/dining_story.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/common.dart';

class EatScreen extends ConsumerWidget {
  const EatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dining = ref.watch(diningProvider);
    final isAdmin = ref.watch(authProvider.select((a) => a.value?.isAdmin ?? false));
    final now = ref.now();
    return PageList(
      onRefresh: () => ref.refresh(diningProvider.future).then((_) {}, onError: (_) {}),
      children: [
        const SizedBox(height: 10),
        Semantics(header: true, child: Text('Eat', style: display(31))),
        const SizedBox(height: 14),
        Loadable(
          dining,
          onRetry: () => ref.invalidate(diningProvider),
          builder: (info) {
            if (info.halls.isEmpty) {
              return TineBubble.rich(sad: true, const [
                TextSpan(text: "I don't have any dining halls yet. Check back soon.")
              ]);
            }
            final story = diningStory(info, now);
            final usual = info.usual;
            final pick = nearestOpen(info.halls, now, except: usual?.id);
            const rank = {
              HallState.open: 0, HallState.opensLater: 1, HallState.closesEarly: 2,
              HallState.unconfirmed: 3, HallState.closed: 4,
            };
            final halls = [...info.halls]
              ..sort((a, b) => rank[a.stateAt(now)]!.compareTo(rank[b.stateAt(now)]!));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TineBubble.rich(sad: story.sad, [
                TextSpan(text: story.before),
                bold(story.strong),
                TextSpan(text: story.after),
              ]),
              const SizedBox(height: 12),
              if (usual != null) ...[
                _UsualCard(usual, info.favorite.visits, now),
                const SizedBox(height: 12),
              ],
              for (var i = 0; i < halls.length; i += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final j in [i, i + 1]) ...[
                        if (j > i) const SizedBox(width: 10),
                        Expanded(
                          child: j >= halls.length
                              ? const SizedBox()
                              : _HallCard(halls[j], now,
                                  highlight: halls[j].id == pick?.id,
                                  onTap: isAdmin
                                      ? () => showModalBottomSheet<void>(
                                          context: context,
                                          builder: (_) => _HoursSheet(halls[j], azDay(now)))
                                      : null),
                        ),
                      ],
                    ]),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                  'I check hours every night. I learn your usual spot from visit counts only, never your location history.'
                  '${isAdmin ? ' Admin: tap a hall to correct its hours.' : ''}',
                  style: text(13.5, color: C.muted, height: 1.5)),
            ]);
          },
        ),
      ],
    );
  }
}

class _UsualCard extends StatelessWidget {
  const _UsualCard(this.h, this.visits, this.now);
  final DiningHall h;
  final int visits;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = text(14.5, color: Colors.white);
    final b = text(14.5, color: Colors.white, weight: 800);
    final state = h.stateAt(now);
    final line = switch (state) {
      HallState.unconfirmed => [const TextSpan(text: "Today's hours are unconfirmed")],
      HallState.closed when h.isClosed => [TextSpan(text: h.note ?? 'Closed today')],
      HallState.closed => [const TextSpan(text: 'Closed for the day')],
      HallState.opensLater => [
          const TextSpan(text: 'Opens at '),
          TextSpan(text: clockAmPm(h.opensAt!), style: b),
          if (h.opensLate) TextSpan(text: ' today (usually ${bareHour(h.usualOpensAt!)})'),
        ],
      _ => [
          const TextSpan(text: 'Closes at '),
          TextSpan(text: clockAmPm(h.closesAt!), style: b),
          if (h.closesEarly) TextSpan(text: ' today (usually ${bareHour(h.usualClosesAt!)})'),
        ],
    };
    final left = h.isOpenAt(now) ? h.closesAt!.difference(now) : null;
    return Panel(
      color: C.maroon,
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Overline('Your usual · $visits ${visits == 1 ? 'visit' : 'visits'}'),
            const SizedBox(height: 5),
            Text(h.name, style: display(25, color: Colors.white)),
            const SizedBox(height: 3),
            Text.rich(TextSpan(style: s, children: line)),
          ]),
        ),
        if (left != null)
          Container(
            width: 64, height: 64,
            margin: const EdgeInsets.only(left: 10),
            padding: const EdgeInsets.all(8),
            decoration: const BoxDecoration(color: C.gold, shape: BoxShape.circle),
            child: FittedBox(
              child: Column(children: [
                Text(left.inHours >= 1 ? '${left.inHours}h' : '${left.inMinutes}m',
                    semanticsLabel: left.inHours >= 1
                        ? '${left.inHours} hours'
                        : '${left.inMinutes} minutes',
                    style: display(21)),
                Text('left', style: text(12, weight: 800, height: 1)),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _HallCard extends StatelessWidget {
  const _HallCard(this.h, this.now, {required this.highlight, this.onTap});
  final DiningHall h;
  final DateTime now;
  final bool highlight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final state = h.stateAt(now);
    final (tag, fill, ink, line) = switch (state) {
      HallState.open => ('Open now', C.mint, C.greenText, 'Until ${clockAmPm(h.closesAt!)}'),
      HallState.opensLater => (
          'Opens ${shortHour(h.opensAt!)}', C.butter, C.brownText,
          h.opensLate ? 'Late start today' : 'Until ${clockAmPm(h.closesAt!)}'),
      HallState.closesEarly => (
          'Closes ${shortHour(h.closesAt!)}', C.butter, C.brownText, 'Early close'),
      HallState.closed => (
          'Closed', C.redFill, C.redText,
          h.isClosed ? h.note ?? 'Closed today' : 'Done for today'),
      HallState.unconfirmed => ('Unconfirmed', C.track, C.muted, 'Check hours first'),
    };
    final closed = state == HallState.closed;
    return Panel(
      color: closed ? C.faded : Colors.white,
      border: highlight ? C.green : C.line,
      borderWidth: highlight ? 2.5 : 1.5,
      padding: const EdgeInsets.fromLTRB(15, 14, 13, 14),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Align(
                  alignment: Alignment.topLeft, child: Tag(tag, fill: fill, ink: ink))),
          FoodIcon(h.icon),
        ]),
        Text(h.name, style: display(18.5)),
        const SizedBox(height: 5),
        Text('$line${h.walkMinutes == null ? '' : '\n${h.walkMinutes} min walk'}',
            style: text(13.5, color: C.muted, weight: 600, height: 1.3)),
      ]),
    );
  }
}

/// Admin only: fix today's hours when the scraper got them wrong.
class _HoursSheet extends ConsumerStatefulWidget {
  const _HoursSheet(this.hall, this.day);
  final DiningHall hall;
  final DateTime day;
  @override
  ConsumerState<_HoursSheet> createState() => _HoursSheetState();
}

class _HoursSheetState extends ConsumerState<_HoursSheet> {
  late bool _closed = widget.hall.isClosed;
  late WallTime _open = _wall(widget.hall.opensAt, 7);
  late WallTime _close = _wall(widget.hall.closesAt, 20);
  bool _busy = false;
  String? _error;

  static WallTime _wall(DateTime? t, int fallback) =>
      t == null ? WallTime(fallback, 0) : WallTime(toAz(t).hour, toAz(t).minute);

  Future<void> _pick(bool open) async {
    final t = open ? _open : _close;
    final p = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: t.hour, minute: t.minute));
    if (p != null) {
      setState(() =>
          open ? _open = WallTime(p.hour, p.minute) : _close = WallTime(p.hour, p.minute));
    }
  }

  Future<void> _save() async {
    var closes = _close.on(widget.day);
    // A closing time before the opening time means after midnight.
    if (_close.compareTo(_open) <= 0) closes = closes.add(const Duration(days: 1));
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(actionsProvider).correctHours(widget.hall.id, {
        'day': isoDay(widget.day),
        'is_closed': _closed,
        'opens_at': _closed ? null : _open.on(widget.day).toIso8601String(),
        'closes_at': _closed ? null : closes.toIso8601String(),
      });
      if (mounted) {
        say(context, '${widget.hall.name} updated.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = messageFor(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${widget.hall.name} today', style: display(22)),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Closed all day', style: text(16, weight: 700)),
                    value: _closed,
                    onChanged: (v) => setState(() => _closed = v)),
                if (!_closed)
                  Wrap(spacing: 8, children: [
                    PillButton('Opens ${_open.label}', outline: C.ink, onPressed: () => _pick(true)),
                    PillButton('Closes ${_close.label}', outline: C.ink, onPressed: () => _pick(false)),
                  ]),
                if (_error != null)
                  Text(_error!, style: text(14.5, color: C.redText, weight: 800)),
                const SizedBox(height: 16),
                BigButton('Save hours', busy: _busy, onPressed: _save),
              ]),
        ),
      );
}
