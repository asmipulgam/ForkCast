import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/rrule.dart';
import '../core/time.dart';
import '../data/models.dart';
import '../state/providers.dart';
import '../state/timeline.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> showAddSheet(BuildContext context, DateTime day) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddSheet(day),
    );

enum _Kind { klass, activity, goal }

class _AddSheet extends ConsumerStatefulWidget {
  const _AddSheet(this.day);
  final DateTime day;
  @override
  ConsumerState<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<_AddSheet> {
  static const _codes = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _dayNames = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];

  _Kind _kind = _Kind.klass;
  final _name = TextEditingController();
  String? _buildingId;
  late final Set<int> _days = {widget.day.weekday};
  bool _repeats = false;
  WallTime _start = const WallTime(9, 0), _end = const WallTime(10, 15);
  int _perWeek = 3;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  bool get _weekly => _kind == _Kind.klass || _repeats;

  Future<void> _pick(bool start) async {
    final t = start ? _start : _end;
    final p = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: t.hour, minute: t.minute));
    if (p == null) return;
    setState(() {
      final v = WallTime(p.hour, p.minute);
      start ? _start = v : _end = v;
    });
  }

  String? _problem() {
    if (_name.text.trim().isEmpty) {
      return _kind == _Kind.klass ? 'Add the course name.' : 'Give it a name.';
    }
    if (_kind == _Kind.goal) return null;
    if (_kind == _Kind.klass && _buildingId == null) return 'Pick a building.';
    if (_weekly && _days.isEmpty) return 'Pick at least one day.';
    if (_end.compareTo(_start) <= 0) return 'The end needs to be after the start.';
    return null;
  }

  Future<void> _save() async {
    setState(() => _error = _problem());
    if (_error != null) return;
    final act = ref.read(actionsProvider);
    final name = _name.text.trim();
    final rule = RepeatRule(_days).wire;
    final day = widget.day;
    // First date the activity happens on, starting from the chosen day.
    var first = day;
    while (_weekly && !_days.contains(first.weekday)) {
      first = first.add(const Duration(days: 1));
    }

    String? clash;
    if (_kind != _Kind.goal) {
      final monday = day.subtract(Duration(days: day.weekday - 1));
      clash = findClash(
          _weekly ? [for (final d in _days) monday.add(Duration(days: d - 1))] : [day],
          _start,
          _end,
          ref.read(classesProvider).value ?? const [],
          ref.read(activitiesProvider).value ?? const []);
    }

    setState(() => _busy = true);
    try {
      switch (_kind) {
        case _Kind.klass:
          await act.addClass({
            'course_name': name, 'building_id': _buildingId, 'rrule': rule,
            'start_time': _start.wire, 'end_time': _end.wire,
          });
        case _Kind.activity:
          await act.addActivity({
            'title': name, 'category': name.toLowerCase(),
            if (_repeats) 'rrule': rule,
            'starts_at': _start.on(first).toIso8601String(),
            'ends_at': _end.on(first).toIso8601String(),
          });
        case _Kind.goal:
          await act.addGoal(
              {'category': name.toLowerCase(), 'times_per_week': _perWeek, 'minutes': 60});
      }
      if (!mounted) return;
      say(context,
          clash == null ? '$name is on your plan.' : 'Added, but $name overlaps with $clash.');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = messageFor(e);
          _busy = false;
        });
      }
    }
  }

  Widget _label(String s) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(s, style: text(13.5, color: C.muted, weight: 800)));

  @override
  Widget build(BuildContext context) {
    // Keep these loaded so the overlap check has data to look at.
    ref.watch(classesProvider);
    ref.watch(activitiesProvider);
    final buildings = ref.watch(buildingsProvider);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add to your plan', style: display(24)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final (k, l) in [
                (_Kind.klass, 'Class'), (_Kind.activity, 'Activity'), (_Kind.goal, 'Goal')
              ])
                PillButton(l,
                    selected: _kind == k,
                    fill: _kind == k ? C.gold : Colors.white,
                    outline: _kind == k ? C.ink : C.line,
                    onPressed: () => setState(() {
                          _kind = k;
                          _error = null;
                        })),
            ]),
            _label(switch (_kind) {
              _Kind.klass => 'Course',
              _Kind.activity => 'What is it?',
              _Kind.goal => 'What do you want to do more of?',
            }),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              style: text(16),
              decoration: InputDecoration(
                  hintText: switch (_kind) {
                _Kind.klass => 'CSE 340',
                _Kind.activity => 'Art class',
                _Kind.goal => 'Gym',
              }),
            ),
            if (_kind == _Kind.klass) ...[
              _label('Building'),
              if (buildings.hasError)
                Text("I couldn't load the buildings. Close this and try again.",
                    style: text(14, color: C.redText))
              else
                DropdownButtonFormField<String>(
                  initialValue: _buildingId,
                  isExpanded: true,
                  hint: Text('Choose a building', style: text(16, color: C.muted)),
                  style: text(16),
                  items: [
                    for (final b in buildings.value ?? const <Building>[])
                      DropdownMenuItem(value: b.id, child: Text(b.name)),
                  ],
                  onChanged: (v) => setState(() => _buildingId = v),
                ),
            ],
            if (_kind == _Kind.goal) ...[
              _label('Times a week'),
              Wrap(spacing: 6, children: [
                for (var i = 1; i <= 7; i++)
                  PillButton('$i',
                      selected: _perWeek == i,
                      fill: _perWeek == i ? C.gold : Colors.white,
                      outline: _perWeek == i ? C.ink : C.line,
                      onPressed: () => setState(() => _perWeek = i)),
              ]),
            ] else ...[
              if (_kind == _Kind.activity)
                SwitchListTile(
                  contentPadding: const EdgeInsets.only(top: 6),
                  title: Text('Repeats every week', style: text(15.5, weight: 700)),
                  value: _repeats,
                  onChanged: (v) => setState(() => _repeats = v),
                ),
              if (_weekly) ...[
                _label('Days'),
                Row(children: [
                  for (var d = 1; d <= 7; d++)
                    Expanded(
                      child: Semantics(
                        label: _dayNames[d - 1],
                        selected: _days.contains(d),
                        button: true,
                        excludeSemantics: true,
                        onTap: () => _toggleDay(d),
                        child: InkResponse(
                          onTap: () => _toggleDay(d),
                          child: Container(
                            height: 42,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _days.contains(d) ? C.maroon : Colors.white,
                                border: Border.all(
                                    color: _days.contains(d) ? C.maroon : C.line, width: 1.5)),
                            child: Text(_codes[d - 1],
                                textScaler: TextScaler.noScaling,
                                style: text(15,
                                    weight: 800,
                                    color: _days.contains(d) ? Colors.white : C.ink)),
                          ),
                        ),
                      ),
                    ),
                ]),
              ],
              _label('Time (Arizona)'),
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                PillButton('Starts ${_start.label}', outline: C.ink, onPressed: () => _pick(true)),
                PillButton('Ends ${_end.label}', outline: C.ink, onPressed: () => _pick(false)),
              ]),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                    liveRegion: true,
                    child: Text(_error!, style: text(14.5, color: C.redText, weight: 800))),
              ),
            const SizedBox(height: 20),
            BigButton('Add it', busy: _busy, onPressed: _save),
          ]),
    );
  }

  void _toggleDay(int d) =>
      setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d));
}
