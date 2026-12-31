import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../data/api.dart';

/// Sends opt-in location pings, at most one every 5 minutes, while the app is
/// open. Nothing is stored on the phone.
class LocationService {
  LocationService(this._api);
  final Api _api;
  Timer? _timer;

  static const interval = Duration(minutes: 5);
  static const maxAccuracyMeters = 100.0;

  static bool _granted(LocationPermission p) =>
      p == LocationPermission.always || p == LocationPermission.whileInUse;

  /// Shows the system prompt if needed. Call only after the student opts in.
  Future<bool> requestPermission() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      return _granted(p);
    } catch (_) {
      return false;
    }
  }

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => _ping());
    unawaited(_ping());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _ping() async {
    try {
      if (!_granted(await Geolocator.checkPermission())) return;
      final p = await Geolocator.getCurrentPosition();
      // The student may have opted out while the fix was being taken.
      if (_timer == null || p.accuracy > maxAccuracyMeters) return;
      await _api.post('/location/ping',
          {'lat': p.latitude, 'lng': p.longitude, 'accuracy_m': p.accuracy});
    } catch (_) {
      // A missed ping is harmless; the next one is 5 minutes away.
    }
  }
}
