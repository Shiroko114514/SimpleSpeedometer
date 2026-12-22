import 'package:flutter_test/flutter_test.dart';
import 'package:simplespeedometer/models/location_fix.dart';
import 'package:simplespeedometer/utils/speed_calculator.dart';

LocationFix fix(
  DateTime timestamp,
  double meters, {
  double speed = 0,
  double accuracy = 5,
  double speedAccuracy = 0,
}) => LocationFix(
  latitude: meters / 111195,
  longitude: 0,
  timestamp: timestamp,
  accuracy: accuracy,
  speed: speed,
  speedAccuracy: speedAccuracy,
);

void main() {
  final base = DateTime.utc(2026, 1, 1);
  late SpeedCalculator calculator;
  setUp(() => calculator = SpeedCalculator());

  double? add(
    int seconds,
    double meters, {
    double speed = 0,
    double accuracy = 5,
    double speedAccuracy = 0,
  }) {
    final time = base.add(Duration(seconds: seconds));
    return calculator.add(
      fix(
        time,
        meters,
        speed: speed,
        accuracy: accuracy,
        speedAccuracy: speedAccuracy,
      ),
      now: time,
    );
  }

  test('slow movement accumulates across sub-threshold steps', () {
    double? speed;
    for (var i = 0; i <= 6; i++) {
      speed = add(i, i * 2);
    }
    expect(calculator.distanceMeters, closeTo(12, 0.1));
    expect(speed, closeTo(2, 0.1));
  });

  test('stationary jitter does not accumulate distance', () {
    for (var i = 0; i < 20; i++) {
      expect(add(i, i.isEven ? 2 : -2), 0);
    }
    expect(calculator.distanceMeters, 0);
  });

  test('reject jumps, duplicates, out-of-order and inaccurate fixes', () {
    expect(add(0, 0), 0);
    expect(add(1, 2000), isNull);
    expect(add(1, 10), closeTo(10, 0.1));
    expect(add(1, 20), isNull);
    expect(add(0, 0), isNull);
    expect(add(2, 50, accuracy: 100), isNull);
    expect(calculator.distanceMeters, closeTo(10, 0.1));
    expect(add(2, 20), closeTo(10, 0.1));
    expect(calculator.distanceMeters, closeTo(20, 0.1));
  });

  test('reject stale, future, invalid coordinate and excess speed', () {
    expect(
      calculator.add(fix(base, 0), now: base.add(const Duration(seconds: 5))),
      isNull,
    );
    expect(
      calculator.add(
        fix(base, 0),
        now: base.subtract(const Duration(seconds: 3)),
      ),
      isNull,
    );
    expect(add(0, double.nan), isNull);
    expect(add(0, 0, speed: 500), isNull);
    expect(calculator.lastPosition, isNull);
    expect(calculator.distanceMeters, 0);
  });

  test('gap and explicit pause do not bridge distance', () {
    add(0, 0);
    add(1, 10);
    add(10, 1000);
    expect(calculator.distanceMeters, closeTo(10, 0.1));
    calculator.breakSegment();
    expect(add(11, 1500), 0);
    expect(add(12, 1510), closeTo(10, 0.1));
    expect(calculator.distanceMeters, closeTo(20, 0.1));
    calculator.reset();
    expect(calculator.distanceMeters, 0);
  });

  test('trust accurate native speed and fall back if accuracy is poor', () {
    expect(add(0, 0, speed: 20, speedAccuracy: 1), 20);
    expect(add(1, 10, speed: 80, speedAccuracy: 50), closeTo(10, 0.1));
    expect(add(2, 10, speed: 0, speedAccuracy: 1), 0);
  });
}
