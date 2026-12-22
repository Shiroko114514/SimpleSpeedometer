import 'dart:math' as math;

import '../models/location_fix.dart';

/// Filters fixes before they can affect either displayed speed or trip distance.
class SpeedCalculator {
  static const maxSpeedKmh = 400.0;
  static const maxSpeedMps = maxSpeedKmh / 3.6;
  static const maxAccuracyMeters = 50.0;
  static const maxGap = Duration(seconds: 5);
  static const maxFixAge = Duration(seconds: 5);
  static const _speedWindow = Duration(seconds: 10);
  static const _minSampleSeconds = 0.1;

  LocationFix? _last;
  LocationFix? _distanceAnchor;
  DateTime? _latestTimestamp;
  final List<LocationFix> _recent = [];
  double _distanceMeters = 0;
  double get distanceMeters => _distanceMeters;
  LocationFix? get lastPosition => _last;

  static double _meters(LocationFix a, LocationFix b) {
    // Same spherical Earth radius as the location plugin. Clamp roundoff
    // near antipodes to keep the haversine finite.
    const radius = 6378137.0;
    const radians = math.pi / 180;
    final dLat = (b.latitude - a.latitude) * radians;
    final dLon = (b.longitude - a.longitude) * radians;
    final sinLat = math.sin(dLat / 2);
    final sinLon = math.sin(dLon / 2);
    final h =
        sinLat * sinLat +
        sinLon *
            sinLon *
            math.cos(a.latitude * radians) *
            math.cos(b.latitude * radians);
    return 2 * radius * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }

  static double _seconds(LocationFix a, LocationFix b) =>
      b.timestamp.difference(a.timestamp).inMicroseconds / 1000000;

  // Even if accuracy is unavailable, retain a small noise floor.
  static double _noise(LocationFix a, LocationFix b) =>
      math.max(3.0, math.max(a.accuracy, b.accuracy));

  static bool _validCoordinates(LocationFix p) =>
      p.latitude.isFinite &&
      p.latitude.abs() <= 90 &&
      p.longitude.isFinite &&
      p.longitude.abs() <= 180 &&
      p.accuracy.isFinite &&
      p.accuracy >= 0 &&
      p.accuracy <= maxAccuracyMeters;

  /// Returns null for rejected fixes; zero is a valid stationary reading.
  double? add(LocationFix p, {required DateTime now}) {
    final age = now.difference(p.timestamp);
    if (!_validCoordinates(p) ||
        age >= maxFixAge ||
        age < const Duration(seconds: -1) ||
        (_latestTimestamp != null && !p.timestamp.isAfter(_latestTimestamp!))) {
      return null;
    }

    // An out-of-range positive native reading is anomalous for this app's
    // configured range. Do not turn it into a fictitious 400 km/h reading.
    if (p.speed.isFinite && p.speed > maxSpeedMps) return null;

    final previous = _last;
    if (previous != null) {
      final dt = _seconds(previous, p);
      if (dt < _minSampleSeconds) return null;
      if (p.timestamp.difference(previous.timestamp) > maxGap) {
        breakSegment();
      } else {
        final step = _meters(previous, p);
        // Allow uncertainty in the endpoints, not physically impossible jumps.
        if (!step.isFinite ||
            (step > maxSpeedMps * dt && step > _noise(previous, p))) {
          return null;
        }
      }
    }

    final anchor = _distanceAnchor;
    if (anchor == null) {
      _distanceAnchor = p;
    } else {
      final step = _meters(anchor, p);
      // Keep the anchor until movement exceeds uncertainty. Sub-threshold
      // movement thus accumulates instead of being discarded every sample.
      if (step > _noise(anchor, p)) {
        _distanceMeters += step;
        _distanceAnchor = p;
      }
    }

    _recent.removeWhere(
      (fix) => p.timestamp.difference(fix.timestamp) > _speedWindow,
    );
    var speed = 0.0;
    final nativeReliable =
        p.speed.isFinite &&
        p.speed > 0 &&
        p.speedAccuracy.isFinite &&
        p.speedAccuracy >= 0 &&
        (p.speedAccuracy == 0 ||
            (p.speedAccuracy <= 2 && p.speedAccuracy < p.speed));
    if (nativeReliable) {
      speed = p.speed;
    } else if (!(p.speed == 0 && p.speedAccuracy > 0 && p.speedAccuracy <= 2) &&
        !(_recent.length >= 2 &&
            _meters(_recent.last, p) == 0 &&
            _meters(_recent[_recent.length - 2], p) == 0)) {
      // Prefer the shortest interval with a meaningful displacement; longer
      // intervals also allow slow movement to exceed GPS noise.
      for (final fix in _recent.reversed) {
        final dt = _seconds(fix, p);
        if (dt < _minSampleSeconds) continue;
        final step = _meters(fix, p);
        final derived = step / dt;
        if (step > _noise(fix, p) && derived <= maxSpeedMps) {
          speed = derived;
          break;
        }
      }
    }
    _recent.add(p);
    _last = p;
    _latestTimestamp = p.timestamp;
    return speed;
  }

  /// Never bridge over paused, stale or missing location intervals.
  void breakSegment() {
    _last = null;
    _distanceAnchor = null;
    _recent.clear();
  }

  void reset() {
    breakSegment();
    _latestTimestamp = null;
    _distanceMeters = 0;
  }
}
