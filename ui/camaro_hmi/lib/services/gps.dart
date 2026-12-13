import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

/// Where the car is, from the GPS.
class GpsFix {
  const GpsFix(this.at, {this.speed, this.heading, required this.time});

  final LatLng at;

  /// Metres per second, if known.
  final double? speed;

  /// Degrees clockwise from north, if known (only meaningful while moving).
  final double? heading;
  final DateTime time;
}

/// The GPS receiver (through gpsd on the Pi).
abstract class GpsService extends ChangeNotifier {
  /// The latest position, or null before the first fix (or when the last one is too old).
  GpsFix? get fix;

  /// A GPS receiver is plugged in.
  bool get hasReceiver;

  /// Satellites used for the fix (0 while searching).
  int get satellites;
}

/// No GPS (tests, or a computer without one).
class NoGps extends GpsService {
  @override
  GpsFix? get fix => null;
  @override
  bool get hasReceiver => false;
  @override
  int get satellites => 0;
}

/// A GPS whose position the tests set.
class FakeGps extends GpsService {
  GpsFix? _fix;
  @override
  GpsFix? get fix => _fix;
  @override
  bool hasReceiver = true;
  @override
  int satellites = 8;

  void set(LatLng at, {double? speed, double? heading}) {
    _fix = GpsFix(at, speed: speed, heading: heading, time: DateTime.now());
    notifyListeners();
  }

  void lose() {
    _fix = null;
    notifyListeners();
  }
}

/// Reads gpsd's JSON reports (one per line): TPV for the position, SKY for the satellites,
/// DEVICES for whether a receiver is plugged in. Returns what changed.
class GpsdParser {
  GpsFix? fix;
  bool hasReceiver = false;
  int satellites = 0;

  /// Feeds one line; true if anything shown changed.
  bool line(Map<String, Object?> j) {
    switch (j['class']) {
      case 'TPV':
        final mode = (j['mode'] as num?)?.toInt() ?? 0;
        final lat = (j['lat'] as num?)?.toDouble();
        final lon = (j['lon'] as num?)?.toDouble();
        hasReceiver = true;
        if (mode < 2 || lat == null || lon == null) {
          final had = fix != null;
          fix = null;
          return had;
        }
        final speed = (j['speed'] as num?)?.toDouble();
        fix = GpsFix(
          LatLng(lat, lon),
          speed: speed,
          // The course is noise when standing still.
          heading: speed != null && speed > 1.0 ? (j['track'] as num?)?.toDouble() : null,
          time: DateTime.tryParse('${j['time']}') ?? DateTime.now(),
        );
        return true;
      case 'SKY':
        final used = (j['uSat'] as num?)?.toInt() ??
            ((j['satellites'] as List?)?.where((s) => s is Map && s['used'] == true).length ?? 0);
        if (used == satellites) return false;
        satellites = used;
        return true;
      case 'DEVICES':
        final has = (j['devices'] as List?)?.isNotEmpty ?? false;
        if (has == hasReceiver) return false;
        hasReceiver = has;
        if (!has) fix = null;
        return true;
      case 'DEVICE':
        // A receiver plugged in ("activated") or pulled out (no "activated").
        final has = j['activated'] != null && j['activated'] != 0;
        if (has == hasReceiver) return false;
        hasReceiver = has;
        if (!has) fix = null;
        return true;
    }
    return false;
  }
}
