import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

class TroubleCode {
  const TroubleCode(this.code, this.description, {this.history = false});
  final String code;
  final String description;
  final bool history;
}

/// Engine/transmission data. In the car this comes from the 2012 ECM/TCM on GMLAN (listen-only
/// CAN), through KUKSA.val. Units are US: mph, rpm, °F, psi, volts.
abstract class VehicleService extends ChangeNotifier {
  bool get connected;
  String get source;
  double get speedMph;
  double get rpm;
  double get coolantF;
  double get oilPsi;
  double get transF;
  double get batteryV;
  double get intakeF;
  String get gear; // P R N D 1..6
  bool get reverse;
  List<TroubleCode> get troubleCodes;

  /// Bench/dev only: pretend the car is in reverse (normally from the reverse-light signal).
  void simulateReverse(bool on);
}

/// Fake drive cycle so every screen has something live to show.
class MockVehicleService extends VehicleService {
  MockVehicleService() {
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _tick());
  }

  late final Timer _timer;
  final _rand = Random(67);
  double _t = 0;

  @override
  final bool connected = true;
  @override
  final String source = 'Simulated (no CAN connected)';
  @override
  double speedMph = 0;
  @override
  double rpm = 700;
  @override
  double coolantF = 120;
  @override
  double oilPsi = 40;
  @override
  double transF = 95;
  @override
  double batteryV = 14.2;
  @override
  double intakeF = 78;
  @override
  String gear = 'P';
  @override
  bool reverse = false;
  @override
  final List<TroubleCode> troubleCodes = const [];

  // Upshift points (mph) and rpm-per-mph for gears 1..6 (6L80, roughly).
  static const _shiftAt = [0.0, 15, 25, 35, 45, 52];
  static const _rpmPerMph = [200.0, 120, 85, 67, 57, 28];

  void _tick() {
    _t += 0.2;
    final warm = min(1.0, _t / 120); // warms up over two minutes
    coolantF = 120 + 75 * warm + _noise(0.3);
    transF = 95 + 70 * warm + _noise(0.3);
    intakeF = 78 + _noise(0.5);
    batteryV = 14.2 + _noise(0.03);

    if (reverse) {
      gear = 'R';
      speedMph = 2;
      rpm = 750 + _noise(10);
    } else {
      final c = _t % 60; // 60 s loop: park, pull away, cruise, slow, stop
      if (c < 8) {
        speedMph = 0;
        gear = 'P';
      } else if (c < 22) {
        speedMph = (c - 8) / 14 * 55;
      } else if (c < 42) {
        speedMph = 55 + _noise(0.4);
      } else if (c < 54) {
        speedMph = 55 * (1 - (c - 42) / 12);
      } else {
        speedMph = 0;
      }
      if (c >= 8) {
        var g = 0;
        for (var i = 0; i < _shiftAt.length; i++) {
          if (speedMph >= _shiftAt[i]) g = i;
        }
        gear = speedMph < 0.5 ? 'D' : '${g + 1}';
        rpm = max(700, speedMph * _rpmPerMph[g]) + _noise(15);
      } else {
        rpm = 700 + _noise(12);
      }
    }
    oilPsi = (18 + rpm / 90) * (1.25 - 0.25 * warm) + _noise(0.4);
    notifyListeners();
  }

  double _noise(double amp) => (_rand.nextDouble() * 2 - 1) * amp;

  @override
  void simulateReverse(bool on) {
    reverse = on;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
