import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../widgets/art.dart';
import '../widgets/canvas_feed.dart';
import '../widgets/common.dart';
import 'plan_screen.dart' show confirm;
import 'privacy_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(authProvider).value;
    if (me == null) return const Scaffold();
    final auth = ref.read(authProvider.notifier);
    Future<void> save(Json changes) => attempt(context, () => auth.updateSettings(changes));

    return Scaffold(
      body: SafeArea(
        child: PageList(children: [
          Align(
              alignment: Alignment.centerLeft,
              child: LinkText('Back to Today',
                  size: 15.5, underline: false, onTap: () => Navigator.pop(context))),
          const SizedBox(height: 6),
          Row(children: [
            const Padding(padding: EdgeInsets.only(left: 4, right: 14), child: Tine(size: 36)),
            Expanded(
                child: Semantics(
                    header: true, child: Text('How Tine helps you', style: display(25)))),
          ]),
          const SectionTitle('Nudges'),
          _Group([
            for (final n in Nudge.values)
              _Toggle(n.label, me.nudges[n]!, (v) => save({'nudges': {n.name: v}})),
            _Line(
              'Quiet hours',
              Text('${me.quietStart.label} to ${me.quietEnd.label}',
                  style: text(14.5, color: C.muted, weight: 600)),
              onTap: () => _quietHours(context, me, save),
            ),
          ]),
          const SectionTitle('Your data, your call'),
          _Group([
            _Toggle('Use my location on campus', me.locationOptIn, (v) async {
              if (v && !await ref.read(locationProvider).requestPermission()) {
                if (context.mounted) {
                  say(context, 'Allow location for ForkCast in your phone settings first.');
                }
                return;
              }
              await save({'location_opt_in': v});
            }),
            _Toggle('I bike to class', me.hasBike, (v) async {
              await save({'has_bike': v});
              ref.invalidate(briefingProvider);
              ref.invalidate(travelProvider);
            }),
            _Line(
              'Canvas deadlines',
              me.canvasConnected
                  ? const Tag('Connected', fill: C.mint, ink: C.greenText)
                  : const Tag('Not connected'),
              onTap: () => showCanvasSheet(context),
            ),
          ]),
          const SizedBox(height: 13),
          Panel(
            color: C.butter,
            radius: 20,
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  'I delete location pings within 24 hours and only remember how often you visit each dining hall.',
                  style: text(14.5)),
              LinkText('Read the full privacy notice',
                  size: 14.5, onTap: () => openPrivacy(context)),
            ]),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: _EndButton('Sign out',
                  fill: Colors.white, ink: C.ink, onPressed: () => attempt(context, auth.signOut)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _EndButton('Delete account', fill: C.redFill, ink: C.redText, onPressed: () async {
                final yes = await confirm(
                    context,
                    'Delete your account?',
                    "This removes your deadlines, plan, visit counts and settings. It can't be undone.",
                    action: 'Delete everything');
                if (yes && context.mounted) await attempt(context, auth.deleteAccount);
              }),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _quietHours(
      BuildContext context, Me me, Future<void> Function(Json) save) async {
    TimeOfDay tod(WallTime t) => TimeOfDay(hour: t.hour, minute: t.minute);
    final from = await showTimePicker(
        context: context, initialTime: tod(me.quietStart), helpText: 'Quiet hours start');
    if (from == null || !context.mounted) return;
    final to = await showTimePicker(
        context: context, initialTime: tod(me.quietEnd), helpText: 'Quiet hours end');
    if (to == null) return;
    await save({
      'quiet_start': WallTime(from.hour, from.minute).wire,
      'quiet_end': WallTime(to.hour, to.minute).wire,
    });
  }
}

class _EndButton extends StatelessWidget {
  const _EndButton(this.label, {required this.fill, required this.ink, required this.onPressed});
  final String label;
  final Color fill, ink;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: ink,
            minimumSize: const Size.fromHeight(52),
            shape: StadiumBorder(side: BorderSide(color: ink, width: 2)),
            textStyle: text(15.5, weight: 800)),
        child: Text(label, textAlign: TextAlign.center),
      );
}

class _Group extends StatelessWidget {
  const _Group(this.rows);
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Panel(
        border: C.line,
        radius: 20,
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0)
              const Divider(height: 1.5, thickness: 1.5, indent: 17, endIndent: 17, color: C.track),
            r,
          ],
        ]),
      );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.trailing, {this.onTap});
  final String label;
  final Widget trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 4),
            child: Row(children: [
              Expanded(child: Text(label, style: text(15.5, weight: 700, height: 1.25))),
              const SizedBox(width: 10),
              trailing,
            ]),
          ),
        ),
      );
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, this.value, this.onChanged);
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        toggled: value,
        excludeSemantics: true,
        onTap: () => onChanged(!value),
        child: _Line(
          label,
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 50, height: 30,
            padding: const EdgeInsets.all(3),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(
                color: value ? C.maroon : const Color(0xFF9A8A85),
                borderRadius: BorderRadius.circular(15)),
            child: const DecoratedBox(
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: SizedBox.square(dimension: 24)),
          ),
          onTap: () => onChanged(!value),
        ),
      );
}

/// Connect, replace or remove the Canvas feed link.
Future<void> showCanvasSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => const _CanvasSheet());

class _CanvasSheet extends ConsumerStatefulWidget {
  const _CanvasSheet();
  @override
  ConsumerState<_CanvasSheet> createState() => _CanvasSheetState();
}

class _CanvasSheetState extends ConsumerState<_CanvasSheet> {
  final _feed = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    setState(() => _busy = true);
    try {
      await f();
      ref.invalidate(deadlinesProvider);
      if (mounted) {
        say(context, done);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = messageFor(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final connected = ref.watch(authProvider).value?.canvasConnected ?? false;
    final auth = ref.read(authProvider.notifier);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(connected ? 'Canvas is connected' : 'Connect Canvas', style: display(22)),
            const SizedBox(height: 6),
            Text(
                connected
                    ? 'Paste a new link to replace the one I have. I never show the saved link.'
                    : 'I only read due dates, never grades or messages.',
                style: text(15, color: C.muted)),
            const SizedBox(height: 14),
            CanvasFeedField(
                controller: _feed, error: _error, onChanged: (_) => setState(() => _error = null)),
            const SizedBox(height: 12),
            BigButton(connected ? 'Replace link' : 'Connect', busy: _busy, onPressed: () {
              final p = canvasFeedProblem(_feed.text);
              setState(() => _error = p);
              if (p == null) {
                _run(() => auth.setCanvasFeed(normalizeFeed(_feed.text)), 'Canvas is connected.');
              }
            }),
            if (connected) ...[
              const SizedBox(height: 8),
              PillButton('Remove Canvas link',
                  fill: C.redFill,
                  ink: C.redText,
                  onPressed: _busy ? null : () => _run(auth.removeCanvasFeed, 'Canvas link removed.')),
            ],
          ]),
    );
  }
}
