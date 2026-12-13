import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'navigation.dart';
import 'route.dart';

/// Routes from Valhalla's HTTP service (camaro-valhalla, nav/install-nav.sh).
class ValhallaRouter implements RoutePlanner {
  ValhallaRouter({this.base = 'http://127.0.0.1:8002', http.Client? client}) : _client = client ?? http.Client();

  final String base;
  final http.Client _client;

  @override
  Future<NavRoute> route(LatLng from, LatLng to, {double? heading}) async {
    final body = jsonEncode({
      'locations': [
        {
          'lat': from.latitude,
          'lon': from.longitude,
          // Which way the car points, so the route doesn't start with a U-turn.
          if (heading != null) ...{'heading': heading.round(), 'heading_tolerance': 45},
        },
        {'lat': to.latitude, 'lon': to.longitude},
      ],
      'costing': 'auto',
      'units': 'miles',
      'directions_options': {'units': 'miles', 'language': 'en-US'},
    });
    final http.Response res;
    try {
      res = await _client
          .post(Uri.parse('$base/route'), headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const NavUnavailable('Directions took too long. Try again.');
    } catch (_) {
      throw const NavUnavailable('Directions aren\'t running (camaro-valhalla).');
    }
    final json = jsonDecode(res.body);
    if (res.statusCode != 200) {
      // Valhalla says why: no road near the start or the end, too far, ...
      final msg = json is Map ? '${json['error'] ?? ''}' : '';
      throw NavUnavailable(
        msg.contains('No suitable edges') || msg.contains('No path')
            ? 'No road route there.'
            : 'Couldn\'t find a route${msg.isEmpty ? '' : ': $msg'}.',
      );
    }
    return NavRoute.fromValhalla((json as Map).cast<String, Object?>());
  }
}

/// Search from places_service.py (camaro-places, nav/install-nav.sh).
class HttpPlaceSearch implements PlaceSearch {
  HttpPlaceSearch({this.base = 'http://127.0.0.1:8003', http.Client? client}) : _client = client ?? http.Client();

  final String base;
  final http.Client _client;

  @override
  Future<List<Place>> search(String query, {LatLng? near}) => _get('/search', {
    'q': query,
    if (near != null) 'lat': '${near.latitude}',
    if (near != null) 'lon': '${near.longitude}',
  });

  @override
  Future<List<Place>> nearby(List<String> kinds, LatLng near) =>
      _get('/nearby', {'kinds': kinds.join(','), 'lat': '${near.latitude}', 'lon': '${near.longitude}'});

  Future<List<Place>> _get(String path, Map<String, String> query) async {
    final http.Response res;
    try {
      res = await _client.get(Uri.parse('$base$path').replace(queryParameters: query)).timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const NavUnavailable('Search isn\'t running (camaro-places).');
    }
    if (res.statusCode != 200) throw NavUnavailable('Search failed (${res.statusCode}).');
    final json = jsonDecode(utf8.decode(res.bodyBytes));
    return [
      for (final r in (json is Map ? json['results'] as List? : null) ?? const [])
        ?Place.fromJson(r),
    ];
  }
}
