import 'package:intl/intl.dart';

/// Arizona (America/Phoenix) is UTC-7 all year, with no daylight saving.
const _azOffset = Duration(hours: 7);

/// Converts an instant to Arizona wall-clock time. The result is flagged UTC
/// only so that the device's own time zone can never shift it.
DateTime toAz(DateTime instant) => instant.toUtc().subtract(_azOffset);

/// The UTC instant for an Arizona wall-clock time.
DateTime fromAz(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime.utc(y, m, d, h, min).add(_azOffset);

/// Arizona calendar day of an instant, at midnight.
DateTime azDay(DateTime instant) {
  final a = toAz(instant);
  return DateTime.utc(a.year, a.month, a.day);
}

/// Whole calendar days from [from] to [to] in Arizona.
int azDaysBetween(DateTime from, DateTime to) =>
    azDay(to).difference(azDay(from)).inDays;

/// "10:50"
String clock(DateTime instant) => DateFormat('h:mm').format(toAz(instant));

/// "2:00 pm"
String clockAmPm(DateTime instant) =>
    DateFormat('h:mm a').format(toAz(instant)).toLowerCase();

/// "2 pm", or "2:30 pm" when not on the hour.
String shortHour(DateTime instant) {
  final a = toAz(instant);
  return DateFormat(a.minute == 0 ? 'h a' : 'h:mm a').format(a).toLowerCase();
}

/// "2", or "2:30" when not on the hour.
String bareHour(DateTime instant) {
  final a = toAz(instant);
  return DateFormat(a.minute == 0 ? 'h' : 'h:mm').format(a);
}

String weekdayShort(DateTime instant) => DateFormat('EEE').format(toAz(instant));
String weekdayLong(DateTime instant) => DateFormat('EEEE').format(toAz(instant));
String headerDate(DateTime instant) =>
    DateFormat('EEE, MMM d').format(toAz(instant));

/// "yyyy-MM-dd"
String isoDay(DateTime day) => DateFormat('yyyy-MM-dd').format(day);

/// A wall-clock time such as a class start or the edge of quiet hours.
class WallTime implements Comparable<WallTime> {
  const WallTime(this.hour, this.minute);

  factory WallTime.parse(String s) {
    final p = s.split(':');
    return WallTime(int.parse(p[0]), int.parse(p[1]));
  }

  final int hour;
  final int minute;
  int get minutes => hour * 60 + minute;

  /// The instant this time falls on, for an Arizona calendar [day].
  DateTime on(DateTime day) =>
      fromAz(day.year, day.month, day.day, hour, minute);

  /// "HH:mm"
  String get wire =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get label => shortHour(on(DateTime.utc(2027)));

  @override
  int compareTo(WallTime other) => minutes.compareTo(other.minutes);
}

/// Source of "now". The mock backend's data is set on a fixed morning, so the
/// demo clock starts there and then runs at normal speed.
class Clock {
  Clock.real() : _offset = Duration.zero;
  Clock.startingAt(DateTime start)
      : _offset = start.difference(DateTime.now());

  final Duration _offset;
  DateTime now() => DateTime.now().toUtc().add(_offset);

  /// The device time at which this clock will read [t].
  DateTime toDevice(DateTime t) => t.subtract(_offset);
}
