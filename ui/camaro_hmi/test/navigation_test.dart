import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/app.dart';
import 'package:camaro_hmi/services/camera.dart';
import 'package:camaro_hmi/services/gps.dart';
import 'package:camaro_hmi/services/gpsd.dart';
import 'package:camaro_hmi/services/knob.dart';
import 'package:camaro_hmi/services/media.dart';
import 'package:camaro_hmi/services/nav_http.dart';
import 'package:camaro_hmi/services/navigation.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:camaro_hmi/services/route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

import 'route_test.dart' show fixtureRoute;

const otherton = Place('200 Main Street', LatLng(35.005, -96.5898), detail: 'Otherton', kind: 'address');

/// Routes from the recorded Valhalla answer; counts the requests.
class FakeRouter implements RoutePlanner {
  final asked = <(LatLng, LatLng, double?)>[];
  Object? fail;

  @override
  Future<NavRoute> route(LatLng from, LatLng to, {double? heading}) async {
    asked.add((from, to, heading));
    if (fail != null) throw fail!;
    return fixtureRoute();
  }
}

class FakeSearch implements PlaceSearch {
  final queries = <String>[];
  @override
  Future<List<Place>> search(String query, {LatLng? near}) async {
    queries.add(query);
    return query.startsWith('200') ? [otherton] : [];
  }

  @override
  Future<List<Place>> nearby(List<String> kinds, LatLng near) async =>
      kinds.contains('fuel') ? [const Place('QuickFuel', LatLng(35.0105, -96.9895), kind: 'fuel')] : [];
}

void main() {
  group('NavService', () {
    late FakeGps gps;
    late FakeRouter router;
    late NavService nav;
    late MemoryNavStore store;

    setUp(() {
      gps = FakeGps();
      router = FakeRouter();
      store = MemoryNavStore();
      nav = NavService(gps: gps, router: router, search: FakeSearch(), store: store);
    });
    tearDown(() => nav.dispose());

    test('preview, go, follow the turns, arrive', () async {
      final r = fixtureRoute();
      gps.set(r.shape.first, speed: 10, heading: 180);
      await nav.preview(otherton);
      expect(nav.state, NavState.preview);
      expect(nav.route, isNotNull);
      expect(router.asked.single.$1, r.shape.first, reason: 'from the car');
      expect(router.asked.single.$3, 180, reason: 'with the way the car points');
      expect(nav.recents.first.name, '200 Main Street');

      nav.start();
      expect(nav.state, NavState.navigating);
      expect(nav.progress!.next, 1);

      // Along 1st Street: the next turn is onto Main Street.
      gps.set(r.shape[2], speed: 10);
      expect(nav.route!.maneuvers[nav.progress!.next].streets, ['Main Street']);

      // At the end.
      gps.set(r.shape.last, speed: 0);
      expect(nav.state, NavState.arrived);
      nav.stop();
      expect(nav.state, NavState.idle);
      expect(nav.route, isNull);
    });

    test('finds a new route after leaving it for 3 updates', () async {
      final r = fixtureRoute();
      gps.set(r.shape.first, speed: 10);
      await nav.preview(otherton);
      nav.start();
      final away = LatLng(r.shape[2].latitude + 0.01, r.shape[2].longitude);
      gps.set(away, speed: 10, heading: 0);
      gps.set(away, speed: 10, heading: 0);
      expect(router.asked, hasLength(1));
      gps.set(away, speed: 10, heading: 0);
      await Future<void>.delayed(Duration.zero);
      expect(router.asked, hasLength(2));
      expect(router.asked.last.$1, away, reason: 'from where the car is now');
      // Not again straight away.
      for (var i = 0; i < 5; i++) {
        gps.set(away, speed: 10, heading: 0);
      }
      await Future<void>.delayed(Duration.zero);
      expect(router.asked, hasLength(2));
    });

    test('without a GPS the route starts at the map', () async {
      final noGps = FakeGps()..hasReceiver = false;
      final n = NavService(gps: noGps, router: router);
      await n.preview(otherton, from: const LatLng(35.0, -97.0));
      expect(router.asked.single.$1, const LatLng(35.0, -97.0));
      n.dispose();
    });

    test('says why when there is no route', () async {
      router.fail = const NavUnavailable('No road route there.');
      gps.set(const LatLng(35, -97));
      await nav.preview(otherton);
      expect(nav.error, 'No road route there.');
      expect(nav.route, isNull);
    });

    test('remembers recent places, the last position and the demo setting', () async {
      gps.set(const LatLng(35, -97));
      await nav.preview(otherton);
      await nav.preview(const Place('QuickFuel', LatLng(35.0105, -96.9895)));
      await nav.preview(otherton);
      nav.simulate = true;
      nav.saveNow();
      final again = NavService(gps: NoGps(), store: store);
      await Future<void>.delayed(Duration.zero);
      expect([for (final p in again.recents) p.name], ['200 Main Street', 'QuickFuel']);
      expect(again.lastKnown, const LatLng(35, -97));
      expect(again.simulate, isTrue);
      again.dispose();
    });
  });

  testWidgets('demo drive moves along the route by itself', (tester) async {
    final nav = NavService(gps: NoGps(), router: FakeRouter());
    nav.simulate = true;
    await nav.preview(otherton, from: const LatLng(35.0, -97.0));
    nav.start();
    expect(nav.position!.at, fixtureRoute().shape.first);
    await tester.pump(const Duration(seconds: 30));
    expect(nav.progress!.along, greaterThan(250));
    expect(nav.position!.heading, isNotNull);
    nav.stop();
    nav.dispose();
  });

  test('gpsd reports', () {
    final p = GpsdParser();
    expect(p.line({'class': 'DEVICES', 'devices': [{'path': '/dev/ttyACM0'}]}), isTrue);
    expect(p.hasReceiver, isTrue);
    expect(p.line({'class': 'TPV', 'mode': 1}), isFalse);
    expect(p.fix, isNull);
    expect(p.line({'class': 'SKY', 'uSat': 7}), isTrue);
    expect(p.satellites, 7);
    p.line({'class': 'TPV', 'mode': 3, 'lat': 35.1, 'lon': -97.2, 'speed': 12.5, 'track': 270.0, 'time': '2026-12-13T17:00:00.000Z'});
    expect(p.fix!.at, const LatLng(35.1, -97.2));
    expect(p.fix!.heading, 270);
    p.line({'class': 'TPV', 'mode': 3, 'lat': 35.1, 'lon': -97.2, 'speed': 0.2, 'track': 12.0});
    expect(p.fix!.heading, isNull, reason: 'no direction when standing still');
    p.line({'class': 'DEVICE', 'path': '/dev/ttyACM0'});
    expect(p.hasReceiver, isFalse);
    expect(p.fix, isNull);
  });

  test('reads gpsd over its socket', () async {
    final server = await ServerSocket.bind('127.0.0.1', 0);
    final watch = Completer<String>();
    server.listen((s) {
      s.listen((data) {
        if (!watch.isCompleted) watch.complete(utf8.decode(data));
        s.write('{"class":"VERSION","release":"3.25"}\n');
        s.write('{"class":"DEVICES","devices":[{"path":"/dev/ttyACM0","driver":"u-blox"}]}\n');
        s.write('{"class":"TPV","mode":3,"lat":35.01,"lon":-96.99,"speed":3.0,"track":90.0}\n');
      });
    });
    final gps = GpsdGps(port: server.port);
    final got = Completer<void>();
    gps.addListener(() {
      if (gps.fix != null && !got.isCompleted) got.complete();
    });
    expect(await watch.future.timeout(const Duration(seconds: 5)), contains('?WATCH={"enable":true,"json":true}'));
    await got.future.timeout(const Duration(seconds: 5));
    expect(gps.hasReceiver, isTrue);
    expect(gps.fix!.at, const LatLng(35.01, -96.99));
    expect(gps.fix!.heading, 90);
    gps.dispose();
    await server.close();
  });

  test('asks Valhalla and the search service over HTTP', () async {
    final fixture = File('test/fixtures/valhalla_route.json').readAsStringSync();
    late Map<String, dynamic> sent;
    final client = MockClient((req) async {
      if (req.url.path == '/route') {
        sent = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(fixture, 200);
      }
      if (req.url.path == '/search') {
        expect(req.url.queryParameters['q'], '200 main');
        expect(req.url.queryParameters['lat'], '35.0');
        return http.Response(jsonEncode({'results': [{'name': '200 Main Street', 'detail': 'Otherton', 'kind': 'address', 'lat': 35.005, 'lon': -96.5898, 'km': 37.2}]}), 200);
      }
      if (req.url.path == '/nearby') {
        expect(req.url.queryParameters['kinds'], 'fuel,charging_station');
        return http.Response('{"results": []}', 200);
      }
      return http.Response('{}', 404);
    });
    final route = await ValhallaRouter(client: client).route(const LatLng(35, -97), otherton.at, heading: 92.4);
    expect(route.maneuvers, hasLength(7));
    expect(sent['costing'], 'auto');
    expect((sent['locations'] as List).first['heading'], 92);

    final search = HttpPlaceSearch(client: client);
    final found = await search.search('200 main', near: const LatLng(35.0, -97.0));
    expect(found.single.name, '200 Main Street');
    expect(found.single.at, otherton.at);
    expect(await search.nearby(['fuel', 'charging_station'], const LatLng(35, -97)), isEmpty);

    final noRoute = MockClient((_) async => http.Response('{"error_code":442,"error":"No path could be found for input"}', 400));
    expect(
      () => ValhallaRouter(client: noRoute).route(const LatLng(35, -97), otherton.at),
      throwsA(isA<NavUnavailable>().having((e) => e.message, 'message', 'No road route there.')),
    );
    final down = MockClient((_) async => throw const SocketException('refused'));
    expect(() => HttpPlaceSearch(client: down).search('x y'), throwsA(isA<NavUnavailable>()));
  });

  testWidgets('map page: search, preview, go, turn banner, end', (tester) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gps = FakeGps();
    final search = FakeSearch();
    final nav = NavService(gps: gps, router: FakeRouter(), search: search);
    final start = fixtureRoute().shape.first;
    gps.set(start, speed: 0);

    await tester.pumpWidget(
      CamaroHmi(media: MockMediaService(), phone: MockPhoneService(), camera: NoCameraService(), knob: NoKnob(), nav: nav),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Map').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('No offline map installed'), findsOneWidget);

    // Search with the keyboard.
    await tester.tap(find.byTooltip('Search'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Gas'), findsOneWidget, reason: 'categories before typing');
    for (final k in ['2', '0', '0']) {
      await tester.tap(find.text(k).last);
      await tester.pump();
    }
    await tester.tap(find.text('Space'));
    await tester.tap(find.text('M'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(search.queries.last, '200 m');
    await tester.tap(find.text('200 Main Street'));
    await tester.pump(const Duration(milliseconds: 300));

    // Preview, then go.
    expect(find.text('Go'), findsOneWidget);
    expect(find.textContaining('35 min · 24 mi'), findsOneWidget);
    await tester.tap(find.text('Go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.turn_left_rounded), findsOneWidget, reason: 'turn left onto 1st Street');
    expect(find.text('1st Street'), findsOneWidget);
    expect(find.text('End'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('End'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(nav.state, NavState.idle);

    // Gas near me.
    await tester.tap(find.byTooltip('Search'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('200 Main Street'), findsOneWidget, reason: 'recent');
    await tester.tap(find.text('Gas'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('QuickFuel'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
