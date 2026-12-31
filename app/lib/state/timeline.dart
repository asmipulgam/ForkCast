import '../core/time.dart';
import '../data/models.dart';

/// One row on the Plan screen. Exactly one of the three sources is set.
class PlanEntry {
  PlanEntry.ofClass(ClassSession c, DateTime day)
      : session = c, activity = null, slot = null,
        start = c.start.on(day), end = c.end.on(day);
  PlanEntry.ofActivity(Activity a, DateTime day)
      : session = null, activity = a, slot = null,
        start = a.start.on(day), end = a.end.on(day);
  PlanEntry.ofSlot(FreeSlot s)
      : session = null, activity = null, slot = s, start = s.startsAt, end = s.endsAt;

  final ClassSession? session;
  final Activity? activity;
  final FreeSlot? slot;
  final DateTime start, end;

  String get title => session?.course ?? activity?.title ?? 'Free time';
}

List<PlanEntry> buildTimeline(DateTime day, List<ClassSession> classes,
        List<Activity> activities, List<FreeSlot> slots) =>
    [
      for (final c in classes) if (c.occursOn(day)) PlanEntry.ofClass(c, day),
      for (final a in activities) if (a.occursOn(day)) PlanEntry.ofActivity(a, day),
      for (final s in slots) PlanEntry.ofSlot(s),
    ]..sort((a, b) => a.start.compareTo(b.start));

/// The first commitment on any of [days] that overlaps [start]-[end].
String? findClash(Iterable<DateTime> days, WallTime start, WallTime end,
    List<ClassSession> classes, List<Activity> activities) {
  for (final day in days) {
    for (final e in buildTimeline(day, classes, activities, const [])) {
      if (e.start.isBefore(end.on(day)) && e.end.isAfter(start.on(day))) return e.title;
    }
  }
  return null;
}
