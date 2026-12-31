import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import '../theme.dart';
import '../widgets/canvas_feed.dart';
import '../widgets/common.dart';

const interestNames = ['Fitness', 'Art', 'Music', 'Tech', 'Volunteering', 'Culture', 'Outdoors'];

/// First-run chat with Tine. Every question can be skipped.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});
  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _feed = TextEditingController();
  String? _feedError;
  bool? _location, _bike;
  final _interests = <String>{};
  bool _busy = false;

  int get _answered => [
        _feed.text.trim().isNotEmpty,
        _location != null,
        _bike != null,
        _interests.isNotEmpty,
      ].where((x) => x).length;

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  Future<void> _chooseLocation(bool yes) async {
    final ok = yes && await ref.read(locationProvider).requestPermission();
    if (!mounted) return;
    if (yes && !ok) {
      say(context, "Your phone didn't allow location, so I'll leave it off.");
    }
    setState(() {
      _location = ok;
      _bike = null;
    });
  }

  Future<void> _finish() async {
    final feed = _feed.text.trim();
    final problem = feed.isEmpty ? null : canvasFeedProblem(feed);
    setState(() => _feedError = problem);
    if (problem != null) return;
    setState(() => _busy = true);
    final auth = ref.read(authProvider.notifier);
    await attempt(context, () async {
      if (feed.isNotEmpty) await auth.setCanvasFeed(normalizeFeed(feed));
      await ref.read(apiProvider).put('/me/interests', {'interests': _interests.toList()});
      await auth.updateSettings({
        'location_opt_in': _location ?? false,
        'has_bike': _bike ?? false,
        'setup_complete': true,
      });
    });
    if (mounted) setState(() => _busy = false);
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) => PillButton(label,
      onPressed: onTap,
      selected: selected,
      fill: selected ? C.blush : Colors.white,
      ink: C.maroon,
      outline: C.maroon);

  @override
  Widget build(BuildContext context) {
    const indent = EdgeInsets.only(left: 44);
    final answered = _answered;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageList(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                LinkText('Back',
                    size: 15.5,
                    underline: false,
                    onTap: () => ref.read(authProvider.notifier).signOut()),
                Semantics(
                  label: '$answered of 4 questions answered',
                  child: Row(children: [
                    for (var i = 0; i < 4; i++)
                      Container(
                        width: 22,
                        height: 8,
                        margin: const EdgeInsets.only(left: 6),
                        decoration: BoxDecoration(
                            color: i < answered ? C.maroon : C.line,
                            borderRadius: BorderRadius.circular(4)),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 10),
              Semantics(header: true, child: Text("Let's get to know you", style: display(25))),
              const SizedBox(height: 14),
              TineBubble.rich(const [
                TextSpan(text: 'Where can I find your deadlines? Paste your Canvas calendar feed link.')
              ]),
              const SizedBox(height: 11),
              Padding(
                padding: indent,
                child: CanvasFeedField(
                    controller: _feed,
                    error: _feedError,
                    onChanged: (_) => setState(() => _feedError = null)),
              ),
              const SizedBox(height: 6),
              TineBubble.rich(const [
                TextSpan(
                    text: "Can I use your location while you're on campus? It helps with buses and dining. I only keep visit counts.")
              ]),
              const SizedBox(height: 6),
              Padding(
                padding: indent,
                child: Wrap(spacing: 8, children: [
                  _choice('Sure', _location == true, () => _chooseLocation(true)),
                  _choice('Not now', _location == false, () => _chooseLocation(false)),
                ]),
              ),
              if (_location != null) ...[
                const SizedBox(height: 6),
                if (_bike == null) ...[
                  TineBubble.rich(const [TextSpan(text: 'Got it. And how do you get to class?')]),
                  const SizedBox(height: 6),
                  Padding(
                    padding: indent,
                    child: Wrap(spacing: 8, children: [
                      _choice('I bike', false, () => setState(() => _bike = true)),
                      _choice('No bike', false, () => setState(() => _bike = false)),
                    ]),
                  ),
                ] else
                  Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      decoration: const BoxDecoration(
                          color: C.maroon,
                          borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(20),
                              topRight: Radius.circular(20),
                              bottomLeft: Radius.circular(20),
                              bottomRight: Radius.circular(5))),
                      child: Text(
                          '${_location! ? 'Sure!' : 'Not now.'} ${_bike! ? 'And I bike to class.' : "And I don't have a bike."}',
                          style: text(15.5, color: Colors.white, weight: 800)),
                    ),
                  ),
              ],
              const SizedBox(height: 11),
              TineBubble.rich([
                TextSpan(
                    text: "${_bike != null ? 'Noted! ' : ''}Last one: what do you love? I'll find events for you.")
              ]),
              const SizedBox(height: 6),
              Padding(
                padding: indent,
                child: Wrap(spacing: 7, children: [
                  for (final n in interestNames)
                    PillButton(n,
                        selected: _interests.contains(n),
                        fill: _interests.contains(n) ? C.gold : Colors.white,
                        outline: _interests.contains(n) ? C.ink : C.line,
                        onPressed: () => setState(() =>
                            _interests.contains(n) ? _interests.remove(n) : _interests.add(n))),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
            child: BigButton("Let's go!", busy: _busy, onPressed: _finish),
          ),
        ]),
      ),
    );
  }
}
