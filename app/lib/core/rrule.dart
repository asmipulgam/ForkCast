const _codes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// The part of RRULE that ForkCast schedules use: FREQ=WEEKLY with BYDAY, an
/// optional UNTIL, and FREQ=DAILY.
class RepeatRule {
  RepeatRule(this.weekdays, {this.until});

  factory RepeatRule.parse(String rule) {
    final parts = <String, String>{
      for (final p in rule.replaceFirst('RRULE:', '').split(';'))
        if (p.contains('=')) p.split('=')[0].toUpperCase(): p.split('=')[1],
    };
    final days = parts['FREQ'] == 'DAILY'
        ? {1, 2, 3, 4, 5, 6, 7}
        : {
            for (final d in (parts['BYDAY'] ?? '').split(','))
              if (_codes.contains(d)) _codes.indexOf(d) + 1,
          };
    final u = parts['UNTIL'];
    return RepeatRule(
      days,
      until: u == null || u.length < 8
          ? null
          : DateTime.utc(int.parse(u.substring(0, 4)),
              int.parse(u.substring(4, 6)), int.parse(u.substring(6, 8))),
    );
  }

  /// 1 = Monday to 7 = Sunday.
  final Set<int> weekdays;
  final DateTime? until;

  bool occursOn(DateTime day) =>
      weekdays.contains(day.weekday) && (until == null || !day.isAfter(until!));

  String get wire =>
      'FREQ=WEEKLY;BYDAY=${(weekdays.toList()..sort()).map((d) => _codes[d - 1]).join(',')}';

  /// "Mon, Wed, Fri"
  String get label => weekdays.length == 7
      ? 'Every day'
      : (weekdays.toList()..sort()).map((d) => _names[d - 1]).join(', ');
}
