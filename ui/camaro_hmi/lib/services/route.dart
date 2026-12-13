import 'dart:math';

import 'package:latlong2/latlong.dart';

/// Somewhere to go: a search result, a recent destination, or a point on the map.
class Place {
  const Place(this.name, this.at, {this.detail = '', this.kind = ''});

  final String name;
  final String detail;

  /// 'address', 'city', 'street', or a kind of place like 'fuel' or 'restaurant'.
  final String kind;
  final LatLng at;

  Map<String, Object?> toJson() => {'name': name, 'detail': detail, 'kind': kind, 'lat': at.latitude, 'lon': at.longitude};

  static Place? fromJson(Object? j) {
    if (j is! Map) return null;
    final lat = j['lat'], lon = j['lon'];
    if (lat is! num || lon is! num) return null;
    return Place(
      '${j['name'] ?? ''}',
      LatLng(lat.toDouble(), lon.toDouble()),
      detail: '${j['detail'] ?? ''}',
      kind: '${j['kind'] ?? ''}',
    );
  }

  bool sameAs(Place o) => name == o.name && metresBetween(at, o.at) < 50;
}

/// One instruction of a route ("Turn left onto Main Street").
class Maneuver {
  const Maneuver({
    required this.type,
    required this.instruction,
    required this.streets,
    required this.metres,
    required this.seconds,
    required this.begin,
    required this.end,
    this.exit,
  });

  /// Valhalla's maneuver type (see [ManeuverType]).
  final int type;
  final String instruction;
  final List<String> streets;
  final double metres;
  final double seconds;

  /// Where it starts and ends in the route's [NavRoute.shape].
  final int begin;
  final int end;

  /// The exit number or sign for highway exits, if any.
  final String? exit;
}

/// Valhalla's maneuver types that matter for the arrow shown.
abstract final class ManeuverType {
  static const start = 1, startRight = 2, startLeft = 3;
  static const destination = 4, destinationRight = 5, destinationLeft = 6;
  static const becomes = 7, continueOn = 8;
  static const slightRight = 9, right = 10, sharpRight = 11, uturnRight = 12, uturnLeft = 13;
  static const sharpLeft = 14, left = 15, slightLeft = 16;
  static const rampStraight = 17, rampRight = 18, rampLeft = 19, exitRight = 20, exitLeft = 21;
  static const stayStraight = 22, stayRight = 23, stayLeft = 24, merge = 25;
  static const roundaboutEnter = 26, roundaboutExit = 27, ferryEnter = 28, ferryExit = 29;
  static const mergeRight = 37, mergeLeft = 38;

  static bool isDestination(int t) => t >= destination && t <= destinationLeft;
}

/// A route from Valhalla: the line to draw and the instructions along it.
class NavRoute {
  NavRoute(this.shape, this.maneuvers, {required this.metres, required this.seconds})
    : along = _cumulative(shape);

  final List<LatLng> shape;
  final List<Maneuver> maneuvers;
  final double metres;
  final double seconds;

  /// Metres from the start to each point of [shape].
  final List<double> along;

  static const _metresPerMile = 1609.344;

  /// Reads Valhalla's /route answer (asked for in miles; stored in metres).
  factory NavRoute.fromValhalla(Map<String, Object?> json) {
    final trip = json['trip'];
    if (trip is! Map) throw const FormatException('No trip in the answer');
    final unitsKm = trip['units'] == 'kilometers';
    final unit = unitsKm ? 1000.0 : _metresPerMile;
    final legs = (trip['legs'] as List?) ?? const [];
    final shape = <LatLng>[];
    final maneuvers = <Maneuver>[];
    for (final (i, leg) in legs.indexed) {
      if (leg is! Map) continue;
      final offset = shape.isEmpty ? 0 : shape.length - 1;
      final points = decodePolyline6('${leg['shape'] ?? ''}');
      shape.addAll(shape.isEmpty ? points : points.skip(1));
      for (final m in (leg['maneuvers'] as List?) ?? const []) {
        if (m is! Map) continue;
        final type = (m['type'] as num?)?.toInt() ?? 0;
        // Only the last leg's arrival counts (a stop on the way isn't the end).
        if (ManeuverType.isDestination(type) && i < legs.length - 1) continue;
        final sign = m['sign'];
        String? exit;
        if (sign is Map) {
          final numbers = sign['exit_number_elements'];
          if (numbers is List && numbers.isNotEmpty && numbers.first is Map) {
            exit = '${(numbers.first as Map)['text']}';
          }
        }
        maneuvers.add(
          Maneuver(
            type: type,
            instruction: '${m['instruction'] ?? ''}',
            streets: [for (final s in (m['street_names'] as List?) ?? const []) '$s'],
            metres: ((m['length'] as num?)?.toDouble() ?? 0) * unit,
            seconds: (m['time'] as num?)?.toDouble() ?? 0,
            begin: offset + ((m['begin_shape_index'] as num?)?.toInt() ?? 0),
            end: offset + ((m['end_shape_index'] as num?)?.toInt() ?? 0),
            exit: exit,
          ),
        );
      }
    }
    if (shape.length < 2 || maneuvers.isEmpty) throw const FormatException('Empty route');
    final summary = trip['summary'];
    final s = summary is Map ? summary : const {};
    return NavRoute(
      shape,
      maneuvers,
      metres: ((s['length'] as num?)?.toDouble() ?? 0) * unit,
      seconds: (s['time'] as num?)?.toDouble() ?? 0,
    );
  }

  static List<double> _cumulative(List<LatLng> pts) {
    final out = List<double>.filled(pts.length, 0);
    for (var i = 1; i < pts.length; i++) {
      out[i] = out[i - 1] + metresBetween(pts[i - 1], pts[i]);
    }
    return out;
  }
}

/// Decodes a Google-style encoded polyline with 6 decimal places (what Valhalla sends).
List<LatLng> decodePolyline6(String s) {
  final out = <LatLng>[];
  var i = 0, lat = 0, lon = 0;
  int next() {
    var result = 0, shift = 0, b = 0;
    do {
      b = s.codeUnitAt(i++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20 && i < s.length);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (i < s.length) {
    lat += next();
    if (i >= s.length) break;
    lon += next();
    out.add(LatLng(lat / 1e6, lon / 1e6));
  }
  return out;
}

const _earth = 6371008.8;

/// Straight-line distance in metres.
double metresBetween(LatLng a, LatLng b) {
  final p1 = a.latitude * pi / 180, p2 = b.latitude * pi / 180;
  final dp = p2 - p1, dl = (b.longitude - a.longitude) * pi / 180;
  final h = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2);
  return 2 * _earth * asin(min(1.0, sqrt(h)));
}

/// Compass bearing from a to b in degrees (0 = north, 90 = east).
double bearing(LatLng a, LatLng b) {
  final p1 = a.latitude * pi / 180, p2 = b.latitude * pi / 180;
  final dl = (b.longitude - a.longitude) * pi / 180;
  final y = sin(dl) * cos(p2);
  final x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl);
  return (atan2(y, x) * 180 / pi + 360) % 360;
}

/// Where the car is along a route.
class RouteProgress {
  const RouteProgress({
    required this.segment,
    required this.along,
    required this.offRoute,
    required this.snapped,
    required this.next,
    required this.toNext,
    required this.remainingMetres,
    required this.remainingSeconds,
  });

  /// The piece of the route line the car is on (between shape points segment and segment+1).
  final int segment;

  /// Metres from the start of the route.
  final double along;

  /// Metres from the car to the route line.
  final double offRoute;

  /// The nearest point on the route.
  final LatLng snapped;

  /// Index into [NavRoute.maneuvers] of the next instruction.
  final int next;

  /// Metres to the next instruction.
  final double toNext;
  final double remainingMetres;
  final double remainingSeconds;

  /// Finds the car on the route. [from] is the last known segment: the search prefers it and
  /// what comes after, so a route that doubles back doesn't jump ahead or behind.
  static RouteProgress locate(NavRoute r, LatLng pos, {int from = 0}) {
    final shape = r.shape;
    final cosLat = cos(pos.latitude * pi / 180);
    // A flat x/y in metres around the car is plenty accurate for a few km.
    double x(LatLng p) => (p.longitude - pos.longitude) * pi / 180 * _earth * cosLat;
    double y(LatLng p) => (p.latitude - pos.latitude) * pi / 180 * _earth;

    var best = 0, bestT = 0.0, bestD = double.infinity, bestScore = double.infinity;
    for (var i = 0; i < shape.length - 1; i++) {
      final ax = x(shape[i]), ay = y(shape[i]), bx = x(shape[i + 1]), by = y(shape[i + 1]);
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0 ? 0.0 : ((-ax * dx - ay * dy) / len2).clamp(0.0, 1.0);
      final px = ax + t * dx, py = ay + t * dy;
      final d = sqrt(px * px + py * py);
      // Going backwards along the route needs a much better match.
      final score = i < from - 1 ? d * 3 + 30 : d;
      if (score < bestScore) {
        best = i;
        bestT = t;
        bestD = d;
        bestScore = score;
      }
    }
    final a = shape[best], b = shape[best + 1];
    final snapped = LatLng(a.latitude + (b.latitude - a.latitude) * bestT, a.longitude + (b.longitude - a.longitude) * bestT);
    final along = r.along[best] + (r.along[best + 1] - r.along[best]) * bestT;

    // The next instruction is the first one that starts ahead of the car.
    var next = r.maneuvers.length - 1;
    for (var m = 1; m < r.maneuvers.length; m++) {
      if (r.along[r.maneuvers[m].begin] > along + 1) {
        next = m;
        break;
      }
    }
    final toNext = max(0.0, r.along[r.maneuvers[next].begin] - along);

    // Time left: the rest of the current stretch, then every instruction after it.
    final cur = r.maneuvers[max(0, next - 1)];
    final curLen = r.along[cur.end] - r.along[cur.begin];
    var seconds = curLen > 0 ? cur.seconds * ((r.along[cur.end] - along) / curLen).clamp(0.0, 1.0) : 0.0;
    for (var m = next; m < r.maneuvers.length; m++) {
      seconds += r.maneuvers[m].seconds;
    }
    return RouteProgress(
      segment: best,
      along: along,
      offRoute: bestD,
      snapped: snapped,
      next: next,
      toNext: toNext,
      remainingMetres: max(0.0, r.along.last - along),
      remainingSeconds: seconds,
    );
  }
}

/// "500 ft", "0.3 mi", "12 mi" (US road signs).
String fmtDistance(double metres) {
  final feet = metres / 0.3048;
  if (feet < 1000) {
    final step = feet < 300 ? 50 : 100;
    return '${max(step, (feet / step).round() * step)} ft';
  }
  final miles = metres / NavRoute._metresPerMile;
  if (miles < 10) return '${miles.toStringAsFixed(1)} mi';
  return '${miles.round()} mi';
}

/// "8 min", "1 h 25 min".
String fmtTripTime(double seconds) {
  final mins = (seconds / 60).round();
  if (mins < 60) return '${max(1, mins)} min';
  final h = mins ~/ 60, m = mins % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}
