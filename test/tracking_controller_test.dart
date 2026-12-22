import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:simplespeedometer/controllers/tracking_controller.dart';
import 'package:simplespeedometer/services/location_service.dart';

import 'helpers/location_fixtures.dart';

class _Location extends LocationService {
  final _streams = <StreamController<Position>>[];
  StreamController<Position> get fixes => _streams.last;
  bool get hasListener => _streams.isNotEmpty && fixes.hasListener;
  Completer<void>? cancellation;
  final pending = <Completer<Position>>[];
  Completer<void>? permission;
  int prepareCalls = 0;

  @override
  Future<void> prepare() {
    prepareCalls++;
    return permission?.future ?? Future.value();
  }

  @override
  Stream<Position> positions() {
    // Use a fresh stream per session, as the native plugin does. Provide an
    // asynchronous onCancel so its cleanup Future belongs to the same fake
    // async zone instead of Dart's shared root-zone no-op Future.
    final stream = StreamController<Position>(
      onCancel: () async {
        await cancellation?.future;
      },
    );
    _streams.add(stream);
    return stream.stream;
  }

  Future<void> close() async {
    for (final stream in _streams) {
      await stream.close();
    }
  }

  @override
  Future<Position> currentPosition() {
    final request = Completer<Position>();
    pending.add(request);
    return request.future;
  }
}

void main() {
  late _Location location;
  late TrackingController controller;
  late DateTime now;

  setUp(() {
    now = DateTime.utc(2026, 1, 1);
    location = _Location();
    controller = TrackingController(location: location, now: () => now);
  });

  tearDown(() async {
    controller.dispose();
    await location.close();
  });

  testWidgets(
    'expired fix clears speed and recovery does not bridge distance',
    (tester) async {
      await controller.start();
      expect(controller.speedKmh, isNull);
      location.fixes.add(fix(now, 0, speed: 20));
      await tester.pump();
      expect(controller.speedKmh, 72);
      await tester.pump(const Duration(seconds: 5));
      expect(controller.speedKmh, isNull);
      expect(controller.statusMessage, contains('GPS 信号丢失'));
      now = now.add(const Duration(seconds: 6));
      location.fixes.add(fix(now, 1000, speed: 10));
      await tester.pump();
      expect(controller.speedKmh, 36);
      expect(controller.distanceMeters, 0);
      await controller.end();
    },
  );

  testWidgets('duplicate stale fix cannot keep the reading alive', (
    tester,
  ) async {
    await controller.start();
    final sample = fix(now, 0, speed: 20);
    location.fixes.add(sample);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    location.fixes.add(sample);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(controller.speedKmh, isNull);
    await controller.end();
  });

  testWidgets('old watchdog response cannot modify a new trip', (tester) async {
    await controller.start();
    await tester.pump(const Duration(seconds: 1));
    final old = location.pending.single;
    await controller.end();
    await controller.start();
    location.fixes.add(fix(now, 0, speed: 10));
    await tester.pump();
    old.complete(
      fix(now.add(const Duration(milliseconds: 500)), 10, speed: 90),
    );
    await tester.pump();
    expect(controller.speedKmh, 36);
    expect(controller.distanceMeters, 0);
    await controller.end();
  });

  testWidgets('concurrent starts only request permission once', (tester) async {
    final permission = location.permission = Completer<void>();
    final first = controller.start();
    await controller.start();
    expect(controller.state, TrackingState.starting);
    expect(location.prepareCalls, 1);
    permission.complete();
    await first;
    expect(controller.state, TrackingState.tracking);
    await controller.end();
  });

  testWidgets('pause waits for stream cleanup before allowing a new start', (
    tester,
  ) async {
    await controller.start();
    final cancellation = location.cancellation = Completer<void>();
    final pausing = controller.pause();

    expect(controller.state, TrackingState.stopping);
    expect(controller.isBusy, true);
    await controller.start();
    expect(location.prepareCalls, 1);
    expect(controller.state, TrackingState.stopping);

    cancellation.complete();
    await pausing;
    expect(controller.state, TrackingState.paused);
    expect(controller.isBusy, false);
    expect(location.hasListener, false);

    await controller.start();
    expect(controller.state, TrackingState.tracking);
    expect(location.prepareCalls, 2);
    expect(location.hasListener, true);
    await controller.end();
  });

  testWidgets('permission failure is surfaced and retry works', (tester) async {
    final permission = location.permission = Completer<void>();
    final start = controller.start();
    permission.completeError(const LocationFailure('权限拒绝'));
    await start;
    expect(controller.state, TrackingState.error);
    expect(controller.statusMessage, '权限拒绝');
    expect(controller.hasSession, false);
    location.permission = null;
    await controller.start();
    expect(controller.state, TrackingState.tracking);
    await controller.end();
  });

  testWidgets('background pauses and foreground requires explicit resume', (
    tester,
  ) async {
    await controller.start();
    location.fixes.add(fix(now, 0, speed: 10));
    await tester.pump();
    now = now.add(const Duration(seconds: 1));
    location.fixes.add(fix(now, 10, speed: 10));
    await tester.pump();
    controller.handleLifecycle(AppLifecycleState.inactive);
    expect(controller.state, TrackingState.tracking);
    controller.handleLifecycle(AppLifecycleState.paused);
    await tester.pump();
    expect(controller.state, TrackingState.paused);
    expect(controller.distanceMeters, closeTo(10, 0.1));
    await controller.start();
    expect(controller.state, TrackingState.paused);
    controller.handleLifecycle(AppLifecycleState.resumed);
    expect(controller.state, TrackingState.paused);
    await controller.start();
    now = now.add(const Duration(seconds: 2));
    location.fixes.add(fix(now, 1000, speed: 10));
    await tester.pump();
    expect(controller.distanceMeters, closeTo(10, 0.1));
    await controller.end();
  });

  testWidgets('background during permission check invalidates startup', (
    tester,
  ) async {
    final permission = location.permission = Completer<void>();
    final starting = controller.start();
    controller.handleLifecycle(AppLifecycleState.paused);
    await tester.pump();
    permission.complete();
    await starting;
    expect(controller.state, TrackingState.idle);
    expect(controller.hasSession, false);
    expect(location.hasListener, false);
  });

  testWidgets('stream error preserves session and permits recovery', (
    tester,
  ) async {
    await controller.start();
    location.fixes.add(fix(now, 0, speed: 10));
    await tester.pump();
    now = now.add(const Duration(seconds: 1));
    location.fixes.add(fix(now, 10, speed: 10));
    await tester.pump();
    location.fixes.addError(StateError('location stream failed'));
    await tester.pump();
    expect(controller.state, TrackingState.error);
    expect(controller.speedKmh, isNull);
    expect(controller.hasSession, true);
    expect(controller.distanceMeters, closeTo(10, 0.1));
    await controller.start();
    expect(controller.state, TrackingState.tracking);
    await controller.end();
  });

  testWidgets('dispose during permission check ignores late completion', (
    tester,
  ) async {
    final pendingLocation = _Location();
    final permission = pendingLocation.permission = Completer<void>();
    final pendingController = TrackingController(location: pendingLocation);
    final starting = pendingController.start();
    pendingController.dispose();
    permission.complete();
    await starting;
    expect(pendingLocation.hasListener, false);
    await pendingLocation.close();
  });
}
