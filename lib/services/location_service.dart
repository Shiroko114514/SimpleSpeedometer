import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum LocationSettingsTarget { app, service }

class LocationFailure implements Exception {
  const LocationFailure(this.message, [this.settingsTarget]);
  final String message;
  final LocationSettingsTarget? settingsTarget;
}

/// Platform access only. Share a pending permission request across restarts.
class LocationService {
  Future<void>? _preparation;

  bool get supportsSettings =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  Future<void> prepare() => _preparation ??= _prepare().whenComplete(() {
    _preparation = null;
  });

  Future<void> _prepare() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
      throw const LocationFailure('当前 Linux 平台不支持定位测速');
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(
        '定位服务未开启，请在系统设置中打开',
        LocationSettingsTarget.service,
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const LocationFailure(
        '定位权限被拒绝，请在设置中允许访问位置',
        LocationSettingsTarget.app,
      );
    }
  }

  LocationSettings get _settings {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
    );
  }

  Stream<Position> positions() =>
      Geolocator.getPositionStream(locationSettings: _settings);

  Future<Position> currentPosition() => Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      timeLimit: Duration(seconds: 3),
    ),
  ).timeout(const Duration(seconds: 3));

  Future<bool> openSettings(LocationSettingsTarget target) =>
      target == LocationSettingsTarget.app
      ? Geolocator.openAppSettings()
      : Geolocator.openLocationSettings();
}
