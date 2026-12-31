import 'package:flutter_test/flutter_test.dart';
import 'package:forkcast/core/rrule.dart';
import 'package:forkcast/core/time.dart';
import 'package:forkcast/data/models.dart';
import 'package:forkcast/screens/travel_screen.dart';
import 'package:forkcast/state/dining_story.dart';
import 'package:forkcast/state/timeline.dart';
import 'package:forkcast/widgets/canvas_feed.dart';

DateTime at(int h, [int m = 0]) => fromAz(2027, 1, 11, h, m);

DiningHall hall(String id,
        {int opens = 7, int closes = 20, bool closed = false, bool stale = false, int walk = 5}) =>
    DiningHall.fromJson({
      'id': id, 'name': id, 'walk_minutes': walk, 'is_closed': closed, 'is_stale': stale,
      'opens_at': closed ? null : at(opens).toIso8601String(),
      'closes_at': closed ? null : at(closes).toIso8601String(),
      'usual_opens_at': at(7).toIso8601String(), 'usual_closes_at': at(20).toIso8601String(),
    });

DiningInfo info(List<DiningHall> h, [String? fav]) =>
    DiningInfo(h, FavoriteHall.fromJson({'hall_id': fav, 'visit_count': 3}));

String say(DiningStory s) => s.before + s.strong + s.after;

void main() {
  group('Arizona time', () {
    test('has no daylight saving', () {
      expect(clockAmPm(DateTime.utc(2027, 1, 11, 18)), '11:00 am');
      expect(clockAmPm(DateTime.utc(2027, 7, 11, 18)), '11:00 am');
    });
    test('counts calendar days, not 24-hour blocks', () {
      expect(azDaysBetween(at(23, 50), fromAz(2027, 1, 12, 0, 10)), 1);
      // 6 pm Monday in Arizona is already Tuesday in UTC.
      expect(isoDay(azDay(at(18))), '2027-01-11');
    });
    test('demo clock converts back to device time', () {
      final c = Clock.startingAt(at(10, 40));
      final wait = c.toDevice(at(10, 50)).difference(DateTime.now());
      expect(wait.inSeconds, closeTo(600, 2));
    });
  });

  group('repeat rules', () {
    test('parse, match and round-trip', () {
      final r = RepeatRule.parse('RRULE:FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=20270113T000000Z');
      expect(r.occursOn(DateTime.utc(2027, 1, 11)), isTrue);
      expect(r.occursOn(DateTime.utc(2027, 1, 12)), isFalse);
      expect(r.occursOn(DateTime.utc(2027, 1, 13)), isTrue);
      expect(r.occursOn(DateTime.utc(2027, 1, 18)), isFalse);
      expect(RepeatRule({5, 1}).wire, 'FREQ=WEEKLY;BYDAY=MO,FR');
      expect(r.label, 'Mon, Wed');
    });
  });

  group('dining', () {
    test('states change at the boundaries', () {
      final h = hall('A', opens: 11, closes: 14);
      expect(h.stateAt(at(10, 59)), HallState.opensLater);
      expect(h.stateAt(at(11)), HallState.closesEarly);
      expect(h.stateAt(at(14)), HallState.closed);
      expect(hall('B').stateAt(at(12)), HallState.open);
    });
    test('stale data never claims a closure or triggers an alert', () {
      final h = hall('A', closed: true, stale: true);
      expect(h.stateAt(at(12)), HallState.unconfirmed);
      expect(usualHasNews(h), isFalse);
      expect(say(diningStory(info([h], 'A'), at(12))), contains("couldn't confirm"));
    });
    test('suggests the nearest open hall, never the usual one', () {
      final i = info([hall('A', closed: true), hall('Far', walk: 9), hall('Near', walk: 2)], 'A');
      expect(say(diningStory(i, at(12))),
          "Your usual spot is closed today. Don't worry, Near has you covered.");
    });
    test('says so plainly when everything is closed', () {
      final i = info([hall('A', closed: true), hall('B', closed: true)], 'A');
      expect(say(diningStory(i, at(12))), startsWith('Every hall is closed'));
      expect(lunchHeadsUp(i, at(12)).rest, 'Nothing else is open right now.');
    });
    test('works before a favorite is known', () {
      expect(say(diningStory(info([hall('A')]), at(12))), contains('A is your closest'));
    });
  });

  group('plan', () {
    final cse = ClassSession.fromJson({
      'id': '1', 'course_name': 'CSE 340', 'rrule': 'FREQ=WEEKLY;BYDAY=MO',
      'start_time': '11:00', 'end_time': '12:15', 'skipped_dates': ['2027-01-18'],
    });
    final mon = DateTime.utc(2027, 1, 11);
    test('leaves out skipped classes', () {
      expect(buildTimeline(mon, [cse], [], []), hasLength(1));
      expect(buildTimeline(DateTime.utc(2027, 1, 18), [cse], [], []), isEmpty);
    });
    test('finds overlaps but allows back-to-back', () {
      expect(findClash([mon], const WallTime(12, 0), const WallTime(13, 0), [cse], []), 'CSE 340');
      expect(findClash([mon], const WallTime(12, 15), const WallTime(13, 0), [cse], []), isNull);
    });
    test('repeating activities do not appear before they start', () {
      final gym = Activity.fromJson({
        'id': 'g', 'title': 'Gym', 'rrule': 'FREQ=WEEKLY;BYDAY=MO',
        'starts_at': at(18).toIso8601String(), 'ends_at': at(19).toIso8601String(),
      });
      expect(gym.occursOn(DateTime.utc(2027, 1, 4)), isFalse);
      expect(gym.occursOn(mon), isTrue);
    });
  });

  test('race summary covers winning, being late and a single option', () {
    Map<String, dynamic> t(List<(String, int)> o, String best, {bool late = false}) => {
          'class': 'X', 'building': 'Y', 'starts_at': at(11).toIso8601String(),
          'leave_by': at(10, 50).toIso8601String(), 'recommended': best, 'arrives_late': late,
          'options': [for (final (m, n) in o) {'mode': m, 'minutes': n}],
        };
    String s(Map<String, dynamic> j) {
      final r = raceSummary(Travel.fromJson(j));
      return r.strong + r.rest;
    }

    expect(s(t([('walk', 14), ('bike', 7), ('bus', 11)], 'bike')),
        "Bike wins today! 7 minutes, and you'll beat the bus by 4.");
    expect(s(t([('walk', 14)], 'walk')), 'Walking wins today! 14 minutes door to door.');
    expect(s(t([('bus', 11), ('walk', 14)], 'bus', late: true)), contains('a little late'));
  });

  test('Canvas feed links are checked before sending', () {
    expect(canvasFeedProblem('https://canvas.asu.edu/feeds/calendars/user_x.ics'), isNull);
    expect(canvasFeedProblem('http://canvas.asu.edu/feeds/calendars/x'), isNotNull);
    expect(canvasFeedProblem('https://canvas.asu.edu/courses/1'), isNotNull);
    expect(canvasFeedProblem('hello'), isNotNull);
    expect(normalizeFeed(' webcal://a.b/feeds/calendars/x '), 'https://a.b/feeds/calendars/x');
  });
}
