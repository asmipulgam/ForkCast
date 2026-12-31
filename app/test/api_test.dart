import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forkcast/core/time.dart';
import 'package:forkcast/data/api.dart';
import 'package:forkcast/data/mock_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockBackend backend;
  late MemoryTokens tokens;
  late SharedPreferences prefs;
  late Api api;
  late List<String> calls;
  bool rejectRefresh = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    backend = MockBackend(Clock.startingAt(MockBackend.demoStart), latency: Duration.zero);
    tokens = MemoryTokens('saved');
    calls = [];
    rejectRefresh = false;
    final dio = Dio()..httpClientAdapter = backend;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
      calls.add('${o.method} ${o.path}');
      if (rejectRefresh && o.path == '/auth/refresh') {
        return h.reject(DioException.badResponse(
            statusCode: 401,
            requestOptions: o,
            response: Response(requestOptions: o, statusCode: 401, data: {'message': 'Revoked'})));
      }
      h.next(o);
    }));
    api = Api(dio: dio, tokens: tokens, prefs: prefs);
  });

  test('parallel requests share one token refresh, and the token rotates', () async {
    await Future.wait([api.get('/me'), api.get('/classes'), api.get('/buildings')]);
    expect(calls.where((c) => c.contains('refresh')), hasLength(1));
    expect(tokens.token, isNot('saved'));
  });

  test('an expired access token is refreshed and the request retried', () async {
    await api.get('/me');
    backend.expireAccess = true;
    expect((await api.get('/me'))['id'], 'user-1');
    expect(calls.where((c) => c.contains('refresh')), hasLength(2));
  });

  test('a rejected refresh token ends the session and clears saved data', () async {
    await api.get('/me');
    var expired = false;
    api.onSessionExpired = () => expired = true;
    backend.expireAccess = true;
    rejectRefresh = true;
    await expectLater(api.get('/me'), throwsA(isA<ApiException>()));
    expect(expired, isTrue);
    expect(tokens.token, isNull);
    expect(prefs.getKeys(), isEmpty);
  });

  test('offline reads use the saved copy; writes fail and keep the session', () async {
    await api.get('/me');
    backend.offline = true;
    expect((await api.get('/me'))['id'], 'user-1');
    await expectLater(api.get('/classes'),
        throwsA(isA<ApiException>().having((e) => e.offline, 'offline', true)));
    await expectLater(api.post('/goals', {}), throwsA(isA<ApiException>()));
    expect(tokens.token, isNotNull);
  });

  test('a cold start offline still shows saved data', () async {
    await api.get('/me');
    backend.offline = true;
    final fresh = Api(dio: api.dio, tokens: tokens, prefs: prefs);
    expect((await fresh.get('/me'))['id'], 'user-1');
    expect(tokens.token, isNotNull);
  });

  test('signing out offline still clears this phone', () async {
    await api.get('/me');
    backend.offline = true;
    await api.signOut();
    expect(tokens.token, isNull);
    expect(prefs.getKeys(), isEmpty);
  });
}
