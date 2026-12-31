import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../core/time.dart';
import '../data/api.dart';
import '../data/mock_backend.dart';
import '../data/models.dart';
import '../services/google_auth.dart';
import '../services/location.dart';
import '../services/nudges.dart';

/// Overridden in main() once loaded.
final prefsProvider = Provider<SharedPreferences>((_) => throw UnimplementedError());
final tokenStoreProvider = Provider<TokenStore>((_) => SecureTokenStore());

final clockProvider = Provider<Clock>((_) =>
    Config.useMock ? Clock.startingAt(MockBackend.demoStart) : Clock.real());

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: Config.apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    contentType: Headers.jsonContentType,
  ));
  if (Config.useMock) {
    dio.httpClientAdapter =
        MockBackend(ref.watch(clockProvider), role: Config.mockRole);
  }
  return dio;
});

final offlineProvider = NotifierProvider<OfflineNotifier, bool>(OfflineNotifier.new);

class OfflineNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) {
    if (state != v) state = v;
  }
}

final apiProvider = Provider<Api>((ref) {
  final api = Api(
      dio: ref.watch(dioProvider),
      tokens: ref.watch(tokenStoreProvider),
      prefs: ref.watch(prefsProvider));
  api.onConnectivity = (off) => ref.read(offlineProvider.notifier).set(off);
  return api;
});

final googleAuthProvider = Provider((_) => GoogleAuth());
final locationProvider = Provider((ref) {
  final s = LocationService(ref.watch(apiProvider));
  ref.onDispose(s.stop);
  return s;
});
final nudgeProvider = Provider((ref) => NudgeService(ref.watch(clockProvider)));

/// The current time, refreshed so "leave by" and "open now" never go stale.
final nowProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final c = ref.watch(clockProvider);
  return Stream.periodic(const Duration(seconds: 20), (_) => c.now());
});

extension NowRef on WidgetRef {
  DateTime now() => watch(nowProvider).value ?? read(clockProvider).now();
}

/// The signed-in student, or null when signed out.
final authProvider = AsyncNotifierProvider<AuthNotifier, Me?>(AuthNotifier.new);

class AuthNotifier extends AsyncNotifier<Me?> {
  Api get _api => ref.read(apiProvider);

  @override
  Future<Me?> build() async {
    final api = ref.watch(apiProvider);
    api.onSessionExpired = () => state = const AsyncData(null);
    if (!await api.hasSession()) return null;
    try {
      return Me.fromJson(await api.get('/me'));
    } on ApiException catch (e) {
      if (e.status == 401) return null;
      rethrow;
    }
  }

  /// False when the student cancelled.
  Future<bool> signIn() async {
    final token = await ref.read(googleAuthProvider).idToken();
    if (token == null) return false;
    await _api.signIn(token);
    state = AsyncData(Me.fromJson(await _api.get('/me')));
    return true;
  }

  Future<void> updateSettings(Json changes) async =>
      state = AsyncData(Me.fromJson(await _api.patch('/me/settings', changes)));

  Future<void> setCanvasFeed(String url) async => state =
      AsyncData(Me.fromJson(await _api.put('/me/canvas-feed', {'feed_url': url})));

  Future<void> removeCanvasFeed() async =>
      state = AsyncData(Me.fromJson(await _api.delete('/me/canvas-feed')));

  Future<void> signOut() async {
    await _api.signOut();
    await _forget();
  }

  Future<void> deleteAccount() async {
    await _api.delete('/me');
    await _api.clearSession();
    await _forget();
  }

  Future<void> _forget() async {
    ref.read(locationProvider).stop();
    await ref.read(nudgeProvider).cancelAll();
    await ref.read(googleAuthProvider).signOut();
    ref.invalidate(tabProvider);
    ref.invalidate(laterProvider);
    state = const AsyncData(null);
  }
}

/// A GET whose result belongs to the signed-in student.
FutureProvider<T> _load<T>(Future<T> Function(Api api) f) =>
    FutureProvider.autoDispose<T>((ref) {
      ref.watch(authProvider.select((a) => a.value?.id));
      return f(ref.watch(apiProvider));
    });

final briefingProvider =
    _load((a) async => Briefing.fromJson(await a.get('/briefing/today')));
final progressProvider =
    _load((a) async => Progress.fromJson(await a.get('/me/progress')));
final deadlinesProvider =
    _load((a) async => parseList(await a.get('/deadlines?days=7'), Deadline.fromJson));
final classesProvider =
    _load((a) async => parseList(await a.get('/classes'), ClassSession.fromJson));
final activitiesProvider =
    _load((a) async => parseList(await a.get('/activities'), Activity.fromJson));
final goalsProvider =
    _load((a) async => parseList(await a.get('/goals'), Goal.fromJson));
final buildingsProvider =
    _load((a) async => parseList(await a.get('/buildings'), Building.fromJson));
final eventsProvider = _load(
    (a) async => parseList(await a.get('/events/recommended'), CampusEvent.fromJson));
final diningProvider = _load((a) async {
  final (halls, fav) =
      await (a.get('/dining/halls'), a.get('/dining/favorite')).wait;
  return DiningInfo(parseList(halls, DiningHall.fromJson),
      FavoriteHall.fromJson((fav as Map).cast()));
});
final travelProvider = _load((a) async {
  final j = await a.get('/travel/next-class');
  return j == null || j == '' ? null : Travel.fromJson((j as Map).cast());
});

/// Free slots for an Arizona day written yyyy-MM-dd.
final freeTimeProvider =
    FutureProvider.autoDispose.family<List<FreeSlot>, String>((ref, day) async {
  ref.watch(authProvider.select((a) => a.value?.id));
  return parseList(
      await ref.watch(apiProvider).get('/free-time?date=$day'), FreeSlot.fromJson);
});

enum AppTab { today, quests, plan, eat, explore }

final tabProvider = NotifierProvider<TabNotifier, AppTab>(TabNotifier.new);

class TabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.today;
  void go(AppTab t) => state = t;
}

/// Quest ideas the student answered "Later" to, until the app restarts.
final laterProvider = NotifierProvider<LaterNotifier, Set<String>>(LaterNotifier.new);

class LaterNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};
  void add(String title) => state = {...state, title};
}

/// Changes to the student's data. Each one refreshes the screens it affects.
final actionsProvider = Provider(Actions.new);

class Actions {
  Actions(this._ref);
  final Ref _ref;
  Api get _api => _ref.read(apiProvider);

  void _planChanged() {
    _ref.invalidate(classesProvider);
    _ref.invalidate(activitiesProvider);
    _ref.invalidate(goalsProvider);
    _ref.invalidate(freeTimeProvider);
    _ref.invalidate(briefingProvider);
    _ref.invalidate(travelProvider);
    _ref.invalidate(eventsProvider);
  }

  Future<void> setDone(Deadline d, bool done) async {
    await _api.patch('/deadlines/${d.id}', {'done': done});
    _ref.invalidate(deadlinesProvider);
    _ref.invalidate(progressProvider);
    _ref.invalidate(briefingProvider);
    _ref.invalidate(freeTimeProvider);
  }

  Future<void> addClass(Json body) => _then(_api.post('/classes', body));
  Future<void> removeClass(String id) => _then(_api.delete('/classes/$id'));
  Future<void> skipClass(String id, DateTime day) =>
      _then(_api.post('/classes/$id/skip', {'date': isoDay(day)}));
  Future<void> addActivity(Json body) => _then(_api.post('/activities', body));
  Future<void> removeActivity(String id) => _then(_api.delete('/activities/$id'));
  Future<void> addGoal(Json body) => _then(_api.post('/goals', body));
  Future<void> removeGoal(String id) => _then(_api.delete('/goals/$id'));

  Future<void> planStudy(String title, DateTime start, DateTime end) =>
      addActivity(_study(title, start, end));

  Json _study(String title, DateTime start, DateTime end) => {
        'title': 'Work on $title',
        'category': 'study',
        'starts_at': start.toIso8601String(),
        'ends_at': end.toIso8601String(),
      };

  Future<void> addIdeas(List<SlotIdea> ideas) async {
    try {
      for (final i in ideas) {
        await (i.eventId != null
            ? _api.post('/events/${i.eventId}/add-to-schedule')
            : _api.post('/activities', _study(i.title, i.startsAt, i.endsAt)));
      }
    } finally {
      _planChanged(); // Even if only the first one was saved.
    }
  }

  Future<void> addEvent(String id) => _then(_api.post('/events/$id/add-to-schedule'));
  Future<void> eventFeedback(String id, String action) async {
    await _api.post('/events/$id/feedback', {'action': action});
    _ref.invalidate(eventsProvider);
    _ref.invalidate(freeTimeProvider);
  }

  Future<void> correctHours(String hallId, Json body) async {
    await _api.put('/admin/dining/$hallId/hours', body);
    _ref.invalidate(diningProvider);
  }

  Future<void> _then(Future<dynamic> f) async {
    await f;
    _planChanged();
  }
}
