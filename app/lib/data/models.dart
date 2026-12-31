import '../core/rrule.dart';
import '../core/time.dart';

typedef Json = Map<String, dynamic>;

DateTime? _time(Object? v) => v == null ? null : DateTime.parse(v as String).toUtc();
List<T> parseList<T>(Object? v, T Function(Json) f) =>
    [for (final e in (v as List? ?? const [])) f((e as Map).cast<String, dynamic>())];
Json? _obj(Object? v) => (v as Map?)?.cast<String, dynamic>();

enum Nudge {
  briefing('Morning briefing at 7:00'),
  deadlines('Quest reminders'),
  travel('Time to leave for class'),
  dining('Dining heads-ups'),
  events('Side quest ideas, max 2 a day');

  const Nudge(this.label);
  final String label;
}

class Me {
  Me.fromJson(Json j)
      : id = j['id'],
        name = j['name'] ?? '',
        role = j['role'] ?? 'student',
        locationOptIn = j['location_opt_in'] ?? false,
        hasBike = j['has_bike'] ?? false,
        quietStart = WallTime.parse(j['quiet_start'] ?? '22:00'),
        quietEnd = WallTime.parse(j['quiet_end'] ?? '07:00'),
        canvasConnected = j['canvas_connected'] ?? false,
        setupComplete = j['setup_complete'] ?? true,
        nudges = {
          for (final n in Nudge.values)
            n: (_obj(j['nudges'])?[n.name] ?? true) as bool,
        };

  final String id, name, role;
  final bool locationOptIn, hasBike, canvasConnected, setupComplete;
  final WallTime quietStart, quietEnd;
  final Map<Nudge, bool> nudges;
  bool get isAdmin => role == 'admin';
}

class Deadline {
  Deadline.fromJson(Json j)
      : id = j['id'],
        course = j['course_name'] ?? '',
        title = j['title'],
        shortTitle = j['short_title'] ?? j['title'],
        dueAt = _time(j['due_at'])!,
        done = j['done'] ?? false,
        doneAt = _time(j['done_at']),
        xp = j['xp'],
        isBoss = j['is_boss'] ?? false,
        doubleXpToday = j['double_xp_today'] ?? false;

  final String id, course, title, shortTitle;
  final DateTime dueAt;
  final bool done, isBoss, doubleXpToday;
  final DateTime? doneAt;
  final int? xp;

  /// "Finished 2 days early. Nice!"
  String get finishedLabel {
    if (doneAt == null) return 'Finished';
    final d = azDaysBetween(doneAt!, dueAt);
    if (d > 0) return 'Finished $d ${d == 1 ? 'day' : 'days'} early. Nice!';
    return doneAt!.isAfter(dueAt) ? 'Finished late, but finished!' : 'Finished on time';
  }
}

class QuestBadge {
  QuestBadge.fromJson(Json j)
      : key = j['key'],
        name = j['name'],
        earned = j['earned'] ?? false;
  final String key, name;
  final bool earned;
}

class Progress {
  Progress.fromJson(Json j)
      : level = j['level'],
        levelName = j['level_name'],
        xp = j['xp'],
        nextLevelXp = j['next_level_xp'],
        streakDays = j['streak_days'] ?? 0,
        badges = parseList(j['badges'], QuestBadge.fromJson);
  final int level, xp, nextLevelXp, streakDays;
  final String levelName;
  final List<QuestBadge> badges;
}

class Building {
  Building.fromJson(Json j)
      : id = j['id'],
        name = j['name'];
  final String id, name;
}

class ClassSession {
  ClassSession.fromJson(Json j)
      : id = j['id'],
        course = j['course_name'],
        building = j['building_name'] ?? '',
        rule = RepeatRule.parse(j['rrule']),
        start = WallTime.parse(j['start_time']),
        end = WallTime.parse(j['end_time']),
        skipped = {...(j['skipped_dates'] as List? ?? const []).cast<String>()};
  final String id, course, building;
  final RepeatRule rule;
  final WallTime start, end;
  final Set<String> skipped;

  bool occursOn(DateTime day) =>
      rule.occursOn(day) && !skipped.contains(isoDay(day));
}

class Activity {
  Activity.fromJson(Json j)
      : id = j['id'],
        title = j['title'],
        place = j['place'],
        note = j['note'],
        category = j['category'] ?? 'other',
        rule = j['rrule'] == null ? null : RepeatRule.parse(j['rrule']),
        startsAt = _time(j['starts_at'])!,
        endsAt = _time(j['ends_at'])!;
  final String id, title, category;
  final String? place, note;
  final RepeatRule? rule;
  final DateTime startsAt, endsAt;

  bool occursOn(DateTime day) {
    final first = azDay(startsAt);
    if (rule == null) return first == day;
    return !day.isBefore(first) && rule!.occursOn(day);
  }

  WallTime get start => WallTime(toAz(startsAt).hour, toAz(startsAt).minute);
  WallTime get end => WallTime(toAz(endsAt).hour, toAz(endsAt).minute);
}

class Goal {
  Goal.fromJson(Json j)
      : id = j['id'],
        category = j['category'],
        perWeek = j['times_per_week'],
        done = j['done_this_week'] ?? 0,
        nextAt = _time(j['next_at']);
  final String id, category;
  final int perWeek, done;
  final DateTime? nextAt;
}

/// Something Tine proposes for a free slot: study time or a campus event.
class SlotIdea {
  SlotIdea.fromJson(Json j)
      : title = j['title'],
        eventId = j['event_id'],
        startsAt = _time(j['starts_at'])!,
        endsAt = _time(j['ends_at'])!;
  final String title;
  final String? eventId;
  final DateTime startsAt, endsAt;
}

class FreeSlot {
  FreeSlot.fromJson(Json j)
      : startsAt = _time(j['starts_at'])!,
        endsAt = _time(j['ends_at'])!,
        ideas = parseList(j['ideas'], SlotIdea.fromJson);
  final DateTime startsAt, endsAt;
  final List<SlotIdea> ideas;
}

enum HallState { open, opensLater, closesEarly, closed, unconfirmed }

class DiningHall {
  DiningHall.fromJson(Json j)
      : id = j['id'],
        name = j['name'],
        icon = j['icon'] ?? 'bowl',
        opensAt = _time(j['opens_at']),
        closesAt = _time(j['closes_at']),
        usualOpensAt = _time(j['usual_opens_at']),
        usualClosesAt = _time(j['usual_closes_at']),
        isClosed = j['is_closed'] ?? false,
        isStale = j['is_stale'] ?? false,
        note = j['note'],
        walkMinutes = j['walk_minutes'];

  final String id, name, icon;
  final DateTime? opensAt, closesAt, usualOpensAt, usualClosesAt;
  final bool isClosed, isStale;
  final String? note;
  final int? walkMinutes;

  bool get closesEarly =>
      closesAt != null && usualClosesAt != null && closesAt!.isBefore(usualClosesAt!);
  bool get opensLate =>
      opensAt != null && usualOpensAt != null && opensAt!.isAfter(usualOpensAt!);

  /// Stale data never claims a hall is open or closed.
  HallState stateAt(DateTime now) {
    if (isStale) return HallState.unconfirmed;
    if (isClosed) return HallState.closed;
    if (opensAt == null || closesAt == null) return HallState.unconfirmed;
    if (now.isBefore(opensAt!)) return HallState.opensLater;
    if (!now.isBefore(closesAt!)) return HallState.closed;
    return closesEarly ? HallState.closesEarly : HallState.open;
  }

  bool isOpenAt(DateTime now) {
    final s = stateAt(now);
    return s == HallState.open || s == HallState.closesEarly;
  }
}

/// The nearest hall that is open now, other than [except].
DiningHall? nearestOpen(List<DiningHall> halls, DateTime now, {String? except}) {
  final open = halls.where((h) => h.id != except && h.isOpenAt(now)).toList()
    ..sort((a, b) => (a.walkMinutes ?? 999).compareTo(b.walkMinutes ?? 999));
  return open.firstOrNull;
}

class FavoriteHall {
  FavoriteHall.fromJson(Json j)
      : hallId = j['hall_id'],
        visits = j['visit_count'] ?? 0;
  final String? hallId;
  final int visits;
}

class DiningInfo {
  DiningInfo(this.halls, this.favorite);
  final List<DiningHall> halls;
  final FavoriteHall favorite;
  DiningHall? get usual =>
      halls.where((h) => h.id == favorite.hallId).firstOrNull;
}

class TravelOption {
  TravelOption.fromJson(Json j)
      : mode = j['mode'],
        minutes = j['minutes'],
        route = j['route'],
        departsAt = _time(j['departs_at']),
        live = j['live'] ?? true;
  final String mode;
  final int minutes;
  final String? route;
  final DateTime? departsAt;

  /// False when the bus time comes from the timetable, not the live feed.
  final bool live;
}

class Travel {
  Travel.fromJson(Json j)
      : course = j['class'],
        building = j['building'],
        startsAt = _time(j['starts_at'])!,
        leaveBy = _time(j['leave_by'])!,
        recommended = j['recommended'],
        arrivesLate = j['arrives_late'] ?? false,
        parkingMinutes = j['parking_minutes'] ?? 0,
        temperatureF = j['temperature_f'],
        options = parseList(j['options'], TravelOption.fromJson)
          ..sort((a, b) => a.minutes.compareTo(b.minutes));
  final String course, building, recommended;
  final DateTime startsAt, leaveBy;
  final bool arrivesLate;
  final int parkingMinutes;
  final int? temperatureF;
  final List<TravelOption> options;

  TravelOption? get best =>
      options.where((o) => o.mode == recommended).firstOrNull ?? options.firstOrNull;
}

class QuestIdea {
  QuestIdea.fromJson(Json j)
      : title = j['title'],
        dueAt = _time(j['due_at'])!,
        startAt = _time(j['suggested_start'])!,
        minutes = j['minutes'];
  final String title;
  final DateTime dueAt, startAt;
  final int minutes;
}

class Briefing {
  Briefing.fromJson(Json j)
      : temperatureF = _obj(j['weather'])?['temperature_f'],
        weather = _obj(j['weather'])?['summary'],
        travel = j['travel'] == null ? null : Travel.fromJson(_obj(j['travel'])!),
        quest = j['quest'] == null ? null : QuestIdea.fromJson(_obj(j['quest'])!);
  final int? temperatureF;
  final String? weather;
  final Travel? travel;
  final QuestIdea? quest;
}

class CampusEvent {
  CampusEvent.fromJson(Json j)
      : id = j['id'],
        title = j['title'],
        interest = j['interest'],
        goal = j['goal'],
        tag = j['tag'],
        startsAt = _time(j['starts_at'])!,
        endsAt = _time(j['ends_at'])!,
        freeFrom = _time(j['free_from']),
        freeTo = _time(j['free_to']),
        walkMinutes = j['walk_minutes'];
  final String id, title;

  /// The student's interest it matched, or the goal it counts toward.
  final String? interest, goal, tag;
  final DateTime startsAt, endsAt;
  final DateTime? freeFrom, freeTo;
  final int? walkMinutes;
}
