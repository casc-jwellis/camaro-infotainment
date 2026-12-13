import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/route.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// A real answer from Valhalla 3.9.3 for the made-up test towns (nav/test/make_test_town.py):
/// Testville's south-west corner to 200 Main Street, Otherton.
NavRoute fixtureRoute() => NavRoute.fromValhalla(
  (jsonDecode(File('test/fixtures/valhalla_route.json').readAsStringSync()) as Map).cast<String, Object?>(),
);

void main() {
  test('decodes polylines with 6 decimals', () {
    // Valhalla's own example points, encoded with precision 6.
    final pts = decodePolyline6('_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI');
    expect(pts, hasLength(3));
    expect(pts[0].latitude, closeTo(38.5, 1e-6));
    expect(pts[0].longitude, closeTo(-120.2, 1e-6));
    expect(pts[2].latitude, closeTo(43.252, 1e-6));
    expect(pts[2].longitude, closeTo(-126.453, 1e-6));
  });

  test('reads a Valhalla route', () {
    final r = fixtureRoute();
    expect(r.maneuvers, hasLength(7));
    expect(r.maneuvers[1].instruction, 'Turn left onto 1st Street.');
    expect(r.maneuvers[1].type, ManeuverType.left);
    expect(r.maneuvers.last.type, ManeuverType.destination);
    expect(r.metres, closeTo(24.2852 * 1609.344, 1));
    expect(r.seconds, closeTo(2087.9, 0.1));
    expect(r.shape.first.latitude, closeTo(35.0, 0.001));
    expect(r.shape.last.longitude, closeTo(-96.59, 0.001));
    // The line's own length agrees with Valhalla's.
    expect(r.along.last, closeTo(r.metres, r.metres * 0.01));
  });

  test('follows the car along the route', () {
    final r = fixtureRoute();
    // Halfway along 1st Street (shape 1..3), a few metres off the line.
    final a = r.shape[1], b = r.shape[2];
    final mid = LatLng((a.latitude + b.latitude) / 2 + 0.00003, (a.longitude + b.longitude) / 2);
    final p = RouteProgress.locate(r, mid);
    expect(p.offRoute, lessThan(10));
    expect(p.next, 2, reason: 'next: turn left onto Main Street');
    expect(p.toNext, closeTo(r.along[r.maneuvers[2].begin] - p.along, 1));
    expect(p.remainingMetres, closeTo(r.along.last - p.along, 1));
    expect(p.remainingSeconds, lessThan(r.seconds));
    expect(p.remainingSeconds, greaterThan(r.seconds - 200));

    // Far from the route.
    final off = RouteProgress.locate(r, LatLng(mid.latitude + 0.01, mid.longitude), from: p.segment);
    expect(off.offRoute, greaterThan(300));

    // At the end.
    final end = RouteProgress.locate(r, r.shape.last, from: 18);
    expect(end.remainingMetres, lessThan(1));
    expect(r.maneuvers[end.next].type, ManeuverType.destination);
  });

  test('distances and times read like road signs', () {
    expect(fmtDistance(30), '100 ft');
    expect(fmtDistance(152), '500 ft');
    expect(fmtDistance(1609.344 * 0.42), '0.4 mi');
    expect(fmtDistance(1609.344 * 23.4), '23 mi');
    expect(fmtTripTime(20), '1 min');
    expect(fmtTripTime(18 * 60), '18 min');
    expect(fmtTripTime(85 * 60), '1 h 25 min');
    expect(fmtTripTime(120 * 60), '2 h');
  });

  test('places round-trip through JSON', () {
    const p = Place('Burger Barn', LatLng(35.0154, -96.9901), detail: '410 Main Street, Testville', kind: 'restaurant');
    final back = Place.fromJson(jsonDecode(jsonEncode(p.toJson())))!;
    expect(back.name, p.name);
    expect(back.detail, p.detail);
    expect(back.kind, p.kind);
    expect(back.sameAs(p), isTrue);
    expect(Place.fromJson({'name': 'x'}), isNull);
  });
}
