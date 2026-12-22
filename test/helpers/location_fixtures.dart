import 'package:geolocator/geolocator.dart';

Position fix(
  DateTime timestamp,
  double meters, {
  double speed = 0,
  double accuracy = 5,
  double speedAccuracy = 0,
}) => Position(
  latitude: meters / 111195,
  longitude: 0,
  timestamp: timestamp,
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: speedAccuracy,
);
