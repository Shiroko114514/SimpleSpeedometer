import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import '../models/location_fix.dart';
import '../services/location_service.dart';
import '../utils/speed_calculator.dart';

enum TrackingState { idle, starting, tracking, stopping, paused, error }

/// Owns the foreground tracking session, including all asynchronous callbacks.
class TrackingController extends ChangeNotifier {
  TrackingController({LocationService? location, DateTime Function()? now})
    : _location = location ?? LocationService(),
      _now = now ?? DateTime.now;

  final LocationService _location;
  final DateTime Function() _now;
  final SpeedCalculator _calculator = SpeedCalculator();
  final Stopwatch _stopwatch = Stopwatch();
  StreamSubscription<Position>? _subscription;
  Timer? _ticker;
  Timer? _expiry;
  int _generation = 0;
  int _ticksSinceFix = 3;
  int? _fetchGeneration;
  bool _disposed = false;
  bool _background = false;
  bool _hasSession = false;
  TrackingState _state = TrackingState.idle;
  String _status = '点击“开始测速”开始';
  double? _speedKmh = 0;
  LocationSettingsTarget? _settingsTarget;

  TrackingState get state => _state;
  bool get hasSession => _hasSession;
  String get statusMessage => _status;
  double? get speedKmh => _speedKmh;
  Duration get elapsed => _stopwatch.elapsed;
  double get distanceMeters => _calculator.distanceMeters;
  LocationFix? get lastPosition => _calculator.lastPosition;
  bool get isBusy =>
      _state == TrackingState.starting || _state == TrackingState.stopping;
  bool get canOpenSettings =>
      _settingsTarget != null && _location.supportsSettings && !isBusy;
  double get averageSpeedKmh => elapsed.inMicroseconds <= 0
      ? 0
      : distanceMeters * 3600000 / elapsed.inMicroseconds;

  bool _current(int generation) => !_disposed && generation == _generation;
  bool _tracking(int generation) =>
      _current(generation) && _state == TrackingState.tracking;

  Future<void> start() async {
    if (_disposed ||
        _background ||
        isBusy ||
        _state == TrackingState.tracking) {
      return;
    }
    final generation = ++_generation;
    _state = TrackingState.starting;
    _settingsTarget = null;
    _status = '正在检查定位权限…';
    notifyListeners();

    try {
      await _location.prepare();
      if (!_current(generation)) return;

      _calculator.breakSegment();
      _speedKmh = null;
      _ticksSinceFix = 3;
      _state = TrackingState.tracking;
      _status = '正在等待有效 GPS 数据…';
      _hasSession = true;
      _stopwatch.start();
      _subscription = _location.positions().listen(
        (position) => _onPosition(generation, position),
        onError: (Object error) {
          if (_tracking(generation)) unawaited(_fail(error));
        },
        // The watchdog can still fetch a fix if the stream closes silently.
      );
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!_tracking(generation)) return;
        _ticksSinceFix++;
        if (_ticksSinceFix >= 3) unawaited(_fetch(generation));
        notifyListeners();
      });
      _armExpiry(generation, SpeedCalculator.maxFixAge);
      notifyListeners();
    } catch (error) {
      if (_current(generation)) await _fail(error);
    }
  }

  void _armExpiry(int generation, Duration remaining) {
    _expiry?.cancel();
    _expiry = Timer(remaining, () {
      if (!_tracking(generation)) return;
      _speedKmh = null;
      _calculator.breakSegment();
      _status = 'GPS 信号丢失，正在重新定位…';
      _ticksSinceFix = 3;
      notifyListeners();
    });
  }

  void _onPosition(int generation, Position position) {
    if (!_tracking(generation)) return;
    final now = _now();
    final speed = _calculator.add(
      LocationFix(
        latitude: position.latitude,
        longitude: position.longitude,
        timestamp: position.timestamp,
        accuracy: position.accuracy,
        speed: position.speed,
        speedAccuracy: position.speedAccuracy,
      ),
      now: now,
    );
    if (speed == null) return;
    _speedKmh = speed * 3.6;
    _status = '测速中...';
    _ticksSinceFix = 0;
    final age = now.difference(position.timestamp);
    _armExpiry(
      generation,
      SpeedCalculator.maxFixAge - (age.isNegative ? Duration.zero : age),
    );
    notifyListeners();
  }

  Future<void> _fetch(int generation) async {
    if (!_tracking(generation) || _fetchGeneration == generation) return;
    _fetchGeneration = generation;
    try {
      final position = await _location.currentPosition();
      _onPosition(generation, position);
    } catch (error) {
      if (_tracking(generation) &&
          (error is PermissionDeniedException ||
              error is LocationServiceDisabledException)) {
        await _fail(error);
      }
      // Timeouts and transient failures leave the expiry timer in charge.
    } finally {
      if (_fetchGeneration == generation) _fetchGeneration = null;
    }
  }

  LocationFailure _describeError(Object error) {
    if (error is LocationFailure) return error;
    if (error is PermissionDeniedException) {
      return const LocationFailure(
        '定位权限被拒绝，请在设置中允许访问位置',
        LocationSettingsTarget.app,
      );
    }
    if (error is LocationServiceDisabledException) {
      return const LocationFailure(
        '定位服务未开启，请在系统设置中打开',
        LocationSettingsTarget.service,
      );
    }
    return const LocationFailure('定位暂时不可用，请检查定位权限或重试');
  }

  Future<void> _fail(Object error) async {
    final failure = _describeError(error);
    await _stop(
      TrackingState.error,
      failure.message,
      settingsTarget: failure.settingsTarget,
    );
  }

  Future<void> pause() async {
    if (_state != TrackingState.tracking) return;
    await _stop(TrackingState.paused, '测速已暂停');
  }

  Future<void> end() async {
    if (isBusy || !_hasSession) return;
    await _stop(TrackingState.idle, '点击“开始测速”开始', reset: true);
  }

  Future<void> _stop(
    TrackingState next,
    String message, {
    bool reset = false,
    LocationSettingsTarget? settingsTarget,
  }) async {
    if (_disposed || _state == TrackingState.stopping) return;
    final generation = ++_generation;
    _state = TrackingState.stopping;
    _stopwatch.stop();
    _ticker?.cancel();
    _expiry?.cancel();
    _ticker = null;
    _expiry = null;
    final subscription = _subscription;
    _subscription = null;
    _calculator.breakSegment();
    _speedKmh = next == TrackingState.error ? null : 0;
    _status = message;
    notifyListeners();
    try {
      await subscription?.cancel();
    } catch (_) {
      // The generation has already invalidated every old callback.
    }
    if (!_current(generation)) return;
    if (reset) {
      _stopwatch.reset();
      _calculator.reset();
      _hasSession = false;
    }
    _settingsTarget = settingsTarget;
    _state = next;
    notifyListeners();
  }

  void handleLifecycle(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _background = false;
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _background = true;
      if (_state == TrackingState.tracking ||
          _state == TrackingState.starting) {
        unawaited(
          _stop(
            _hasSession ? TrackingState.paused : TrackingState.idle,
            '应用进入后台，测速已暂停',
          ),
        );
      }
    }
    // Inactive can be a permission dialog; don't cancel the request.
  }

  Future<void> openSettings() async {
    final target = _settingsTarget;
    final generation = _generation;
    if (!canOpenSettings || target == null) return;
    var opened = false;
    try {
      opened = await _location.openSettings(target);
    } catch (_) {
      // Unsupported settings links are handled with manual guidance.
    }
    if (!opened && _current(generation)) {
      _status = '无法打开设置，请手动检查系统定位权限';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _stopwatch.stop();
    _ticker?.cancel();
    _expiry?.cancel();
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    super.dispose();
  }
}
