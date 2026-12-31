import 'dart:ui' show Size;


import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forkcast/core/time.dart';
import 'package:forkcast/data/api.dart';
import 'package:forkcast/data/mock_backend.dart';
import 'package:forkcast/main.dart';
import 'package:forkcast/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MemoryTokens implements TokenStore {
  MemoryTokens([this.token]);
  String? token;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String? t) async => token = t;
}

/// The whole app on top of an instant mock backend.
class Harness {
  Harness({bool signedIn = true, String role = 'student', DateTime? now})
      : tokens = MemoryTokens(signedIn ? 'saved' : null),
        clock = Clock.startingAt(now ?? MockBackend.demoStart) {
    backend = MockBackend(clock, role: role, latency: Duration.zero);
    dio.httpClientAdapter = backend;
  }

  final MemoryTokens tokens;
  final Clock clock;
  final dio = Dio();
  late final MockBackend backend;

  Future<List<Override>> overrides() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return [
      prefsProvider.overrideWithValue(prefs),
      tokenStoreProvider.overrideWithValue(tokens),
      clockProvider.overrideWithValue(clock),
      dioProvider.overrideWithValue(dio),
    ];
  }

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), double textScale = 1}) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(ProviderScope(
        retry: (_, _) => null, overrides: await overrides(), child: const ForkCastApp()));
    await tester.pumpAndSettle();
  }
}

Future<void> tapText(WidgetTester tester, String label) async {
  final f = find.text(label).hitTestable();
  if (f.evaluate().isEmpty) await tester.ensureVisible(find.text(label).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).hitTestable().first);
  await tester.pumpAndSettle();
}
