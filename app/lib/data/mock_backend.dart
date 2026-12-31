import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/rrule.dart';
import '../core/time.dart';
import 'models.dart';

class _Fail implements Exception {
  _Fail(this.status, this.code, this.message);
  final int status;
  final String code, message;
}

/// In-memory stand-in for the Go API. It plugs in underneath dio, so the app
/// runs exactly the same client code against the mock and the real server.
/// All of it is sample data set on Monday, January 11, 2027.
class MockBackend implements HttpClientAdapter {
  MockBackend(this.clock, {this.role = 'student', this.latency = const Duration(milliseconds: 250)});

  /// 10:40 am in Arizona on the sample Monday.
  static final demoStart = fromAz(2027, 1, 11, 10, 40);

  final Clock clock;
  final String role;
  final Duration latency;

  /// For tests: act as if the phone has no connection.
  bool offline = false;

  /// For tests: make every access token look expired once.
  bool expireAccess = false;

  int _seq = 100;
  String _id(String p) => '$p-${_seq++}';
  static String _at(int d, int h, [int m = 0]) =>
      fromAz(2027, 1, d, h, m).toIso8601String();

  /// Setup shows only after an explicit sign-in; a restored session skips it.
  late final Json me = {
    'id': 'user-1',
    'name': 'Demo Student',
    'email': 'student@example.com',
    'role': role,
    'location_opt_in': true,
    'has_bike': true,
    'quiet_start': '22:00',
    'quiet_end': '07:00',
    'canvas_connected': true,
    'setup_complete': true,
    'nudges': {for (final n in Nudge.values) n.name: true},
  };
  List interests = ['Fitness', 'Art', 'Tech'];

  final buildings = [
    for (final n in [
      'Coor Hall', 'Wexler Hall', 'Durham Hall', 'Hayden Library',
      'Memorial Union', 'Noble Library', 'Fitness complex',
    ])
      {'id': 'b-${n.split(' ').first.toLowerCase()}', 'name': n},
  ];

  late final List<Json> classes = [
    _class('c-1', 'MAT 243', 'Wexler Hall', 'MO,WE,FR', '09:00', '10:15'),
    _class('c-2', 'CSE 340', 'Coor Hall', 'MO,WE', '11:00', '12:15'),
    _class('c-3', 'ENG 102', 'Durham Hall', 'TU,TH', '10:30', '11:45'),
  ];
  static Json _class(String id, String course, String building, String days, String s, String e) => {
        'id': id, 'course_name': course, 'building_name': building,
        'rrule': 'FREQ=WEEKLY;BYDAY=$days', 'start_time': s, 'end_time': e,
        'skipped_dates': <String>[],
      };

  late final List<Json> activities = [
    {
      'id': 'a-1', 'title': 'Lunch at Manzanita', 'note': 'Barrett closes early today',
      'category': 'meal', 'starts_at': _at(11, 12, 30), 'ends_at': _at(11, 13, 15),
    },
    {
      'id': 'a-2', 'title': 'Gym', 'place': 'Fitness complex', 'category': 'gym',
      'rrule': 'FREQ=WEEKLY;BYDAY=MO,WE,FR', 'starts_at': _at(8, 18), 'ends_at': _at(8, 19),
    },
  ];

  late final List<Json> goals = [
    {'id': 'g-1', 'category': 'gym', 'times_per_week': 3, 'minutes': 60, 'done_this_week': 1, 'next_at': _at(11, 18)},
  ];

  late final List<Json> deadlines = [
    {
      'id': 'd-1', 'course_name': 'ENG 102', 'title': 'Essay 2 draft', 'short_title': 'Essay 2',
      'due_at': _at(14, 23, 59), 'done': false, 'xp': 100, 'is_boss': true, 'double_xp_today': true,
    },
    {'id': 'd-2', 'course_name': 'MAT 243', 'title': 'Quiz 3', 'due_at': _at(14, 17), 'done': false, 'xp': 40},
    {'id': 'd-3', 'course_name': 'CSE 340', 'title': 'Lab 4: Linked lists', 'due_at': _at(17, 23, 59), 'done': false, 'xp': 60},
    {
      'id': 'd-4', 'course_name': 'ENG 102', 'title': 'Reading response 1', 'due_at': _at(12, 23, 59),
      'done': true, 'done_at': _at(10, 16), 'xp': 40,
    },
  ];
  int xp = 240;

  late final List<Json> halls = [
    _hall('h-1', 'Barrett', 'burger', 6, _at(11, 7), _at(11, 14)),
    _hall('h-2', 'Manzanita', 'bowl', 4, _at(11, 7), _at(11, 20)),
    _hall('h-3', 'Tooker House', 'pizza', 9, _at(11, 11), _at(11, 20)),
    {..._hall('h-4', 'Hassayampa', 'mug', 12, null, null), 'is_closed': true, 'note': 'Closed for break'},
  ];
  static Json _hall(String id, String name, String icon, int walk, String? opens, String? closes) => {
        'id': id, 'name': name, 'icon': icon, 'walk_minutes': walk,
        'opens_at': opens, 'closes_at': closes,
        'usual_opens_at': _at(11, 7), 'usual_closes_at': _at(11, 20),
        'is_closed': false, 'is_stale': false,
      };

  late final List<Json> events = [
    {
      'id': 'e-1', 'title': 'Clay Club open studio', 'interest': 'Art',
      'starts_at': _at(11, 15, 30), 'ends_at': _at(11, 17),
      'free_from': _at(11, 15), 'free_to': _at(11, 17), 'walk_minutes': 6,
    },
    {
      'id': 'e-2', 'title': 'Intro to Flutter workshop', 'interest': 'Tech', 'tag': 'After class',
      'starts_at': _at(13, 18), 'ends_at': _at(13, 19, 30), 'walk_minutes': 8,
    },
    {
      'id': 'e-3', 'title': 'Sunrise hike club', 'interest': 'Outdoors', 'goal': 'gym', 'tag': 'Goal',
      'starts_at': _at(16, 7), 'ends_at': _at(16, 9),
    },
  ];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    int status = 200;
    Object? body;
    try {
      body = _route(o);
    } on _Fail catch (f) {
      status = f.status;
      body = {'error': f.code, 'message': f.message};
    }
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  Object? _route(RequestOptions o) {
    final uri = Uri.parse(o.path);
    final path = uri.path;
    final body = ((o.data as Map?) ?? const {}).cast<String, dynamic>();
    final key = '${o.method} $path';

    if (key == 'POST /auth/google' || key == 'POST /auth/refresh') {
      if (path.endsWith('google')) {
        me.addAll({'setup_complete': false, 'canvas_connected': false, 'location_opt_in': false, 'has_bike': false});
      }
      expireAccess = false;
      return {'access_token': _id('access'), 'refresh_token': _id('refresh')};
    }
    if (expireAccess || !('${o.headers['Authorization']}'.startsWith('Bearer '))) {
      throw _Fail(401, 'invalid_token', 'Token expired');
    }

    switch (key) {
      case 'POST /auth/logout' || 'DELETE /me' || 'POST /location/ping':
        return {};
      case 'GET /me':
        return me;
      case 'PATCH /me/settings':
        final nudges = body.remove('nudges') as Map?;
        me.addAll(body);
        if (nudges != null) (me['nudges'] as Map).addAll(nudges);
        return me;
      case 'PUT /me/canvas-feed':
        me['canvas_connected'] = true;
        return me;
      case 'DELETE /me/canvas-feed':
        me['canvas_connected'] = false;
        return me;
      case 'GET /me/interests':
        return interests;
      case 'PUT /me/interests':
        return interests = body['interests'] as List;
      case 'GET /me/progress':
        return {
          'level': 3, 'level_name': 'Early Bird', 'xp': xp, 'next_level_xp': 400, 'streak_days': 5,
          'badges': [
            {'key': 'early_bird', 'name': 'Early Bird', 'earned': true},
            {'key': 'streak', 'name': '5-day streak', 'earned': true},
            {'key': 'trophy', 'name': 'First A', 'earned': true},
            {'key': 'locked', 'name': 'Locked', 'earned': false},
          ],
        };
      case 'GET /deadlines':
        return deadlines;
      case 'GET /buildings':
        return buildings;
      case 'GET /classes':
        return classes;
      case 'POST /classes':
        final b = _find(buildings, body['building_id']);
        final c = {...body, 'id': _id('c'), 'building_name': b['name'], 'skipped_dates': <String>[]};
        classes.add(c);
        return c;
      case 'GET /activities':
        return activities;
      case 'POST /activities':
        final a = {...body, 'id': _id('a')};
        activities.add(a);
        return a;
      case 'GET /goals':
        return goals;
      case 'POST /goals':
        final g = {...body, 'id': _id('g'), 'done_this_week': 0};
        goals.add(g);
        return g;
      case 'GET /free-time':
        return _freeTime(uri.queryParameters['date']!);
      case 'GET /dining/halls':
        return halls;
      case 'GET /dining/favorite':
        return {'hall_id': 'h-1', 'visit_count': 9};
      case 'GET /travel/next-class':
        return _travel();
      case 'GET /briefing/today':
        return {
          'weather': {'temperature_f': 98, 'summary': 'sunny'},
          'travel': _travel(),
          'quest': deadlines.first['done'] == true || _studying
              ? null
              : {
                  'title': 'Essay 2', 'due_at': deadlines.first['due_at'],
                  'suggested_start': _at(11, 15), 'minutes': 30,
                },
        };
      case 'GET /events/recommended':
        return events;
    }

    final p = uri.pathSegments;
    switch ((o.method, p)) {
      case ('PATCH', ['deadlines', final id]):
        final d = _find(deadlines, id);
        final done = body['done'] as bool;
        if (done != (d['done'] ?? false)) xp += (done ? 1 : -1) * (d['xp'] as int);
        d['done'] = done;
        d['done_at'] = done ? clock.now().toIso8601String() : null;
        return d;
      case ('DELETE', ['classes', final id]):
        classes.remove(_find(classes, id));
        return {};
      case ('POST', ['classes', final id, 'skip']):
        (_find(classes, id)['skipped_dates'] as List).add(body['date'] as String);
        return {};
      case ('DELETE', ['activities', final id]):
        activities.remove(_find(activities, id));
        return {};
      case ('DELETE', ['goals', final id]):
        goals.remove(_find(goals, id));
        return {};
      case ('POST', ['events', final id, 'add-to-schedule']):
        final e = _find(events, id);
        events.remove(e);
        activities.add({
          'id': _id('a'), 'title': e['title'], 'category': e['goal'] ?? 'event',
          'starts_at': e['starts_at'], 'ends_at': e['ends_at'],
        });
        return {};
      case ('POST', ['events', final id, 'feedback']):
        events.remove(_find(events, id));
        return {};
      case ('PUT', ['admin', 'dining', final id, 'hours']):
        if (role != 'admin') throw _Fail(403, 'forbidden', 'Admins only.');
        final h = _find(halls, id)..addAll(body);
        h['is_stale'] = false;
        h['note'] = null;
        return h;
    }
    throw _Fail(404, 'not_found', "I couldn't find that.");
  }

  /// Returns the stored map itself, so callers can edit or remove it.
  T _find<T extends Map>(List<T> list, Object? id) => list.firstWhere((e) => e['id'] == id,
      orElse: () => throw _Fail(404, 'not_found', "I couldn't find that."));

  bool get _studying => activities.any((a) => a['category'] == 'study');

  List _freeTime(String date) {
    if (date != '2027-01-11') return [];
    final clay = events.where((e) => e['id'] == 'e-1').firstOrNull;
    final ideas = [
      if (!_studying) {'title': 'Essay 2', 'starts_at': _at(11, 15), 'ends_at': _at(11, 15, 30)},
      if (clay != null) {'title': 'Clay Club', 'event_id': 'e-1', 'starts_at': clay['starts_at'], 'ends_at': clay['ends_at']},
    ];
    if (ideas.isEmpty) return [];
    return [
      {'starts_at': ideas.first['starts_at'], 'ends_at': _at(11, 17), 'ideas': ideas},
    ];
  }

  Json? _travel() {
    final now = clock.now();
    final today = azDay(now);
    final next = classes
        .where((c) =>
            RepeatRule.parse(c['rrule']).occursOn(today) &&
            !(c['skipped_dates'] as List).contains(isoDay(today)))
        .map((c) => (c, WallTime.parse(c['start_time']).on(today)))
        .where((c) => c.$2.isAfter(now))
        .toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    if (next.isEmpty) return null;
    final (c, starts) = next.first;
    final bike = me['has_bike'] == true;
    return {
      'class': c['course_name'], 'building': c['building_name'],
      'starts_at': starts.toIso8601String(),
      'leave_by': starts.subtract(Duration(minutes: bike ? 10 : 18)).toIso8601String(),
      'recommended': bike ? 'bike' : 'bus',
      'parking_minutes': bike ? 2 : 0,
      'temperature_f': 98,
      'options': [
        {'mode': 'walk', 'minutes': 14},
        if (bike) {'mode': 'bike', 'minutes': 7},
        {
          'mode': 'bus', 'minutes': 11, 'route': 'Orbit Earth',
          'departs_at': starts.subtract(const Duration(minutes: 18)).toIso8601String(),
        },
      ],
    };
  }
}
