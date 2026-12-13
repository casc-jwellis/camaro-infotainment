import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'gps.dart';
import 'route.dart';

/// Works out routes (Valhalla on the Pi).
abstract class RoutePlanner {
  /// A route for driving from [from] to [to]. [heading] (degrees) is which way the car points,
  /// so a new route doesn't start with a U-turn.
  Future<NavRoute> route(LatLng from, LatLng to, {double? heading});
}

/// Finds places by name and nearby places by kind (places_service.py on the Pi).
abstract class PlaceSearch {
  Future<List<Place>> search(String query, {LatLng? near});
  Future<List<Place>> nearby(List<String> kinds, LatLng near);
}

/// Neither is installed (no maps yet).
class NoRouter implements RoutePlanner {
  @override
  Future<NavRoute> route(LatLng from, LatLng to, {double? heading}) =>
      Future.error(const NavUnavailable('Directions aren\'t installed yet (nav/install-nav.sh).'));
}

class NoPlaceSearch implements PlaceSearch {
  @override
  Future<List<Place>> search(String query, {LatLng? near}) =>
      Future.error(const NavUnavailable('Search isn\'t installed yet (nav/install-nav.sh).'));
  @override
  Future<List<Place>> nearby(List<String> kinds, LatLng near) => search('');
}

/// A message for the screen when directions or search can't be had.
class NavUnavailable implements Exception {
  const NavUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Kept between runs: recent destinations and the last place the car was.
abstract class NavStore {
  Future<Map<String, Object?>> load();
  Future<void> save(Map<String, Object?> data);
}

class MemoryNavStore implements NavStore {
  Map<String, Object?> data = {};
  @override
  Future<Map<String, Object?>> load() async => {...data};
  @override
  Future<void> save(Map<String, Object?> d) async => data = {...d};
}

enum NavState { idle, preview, navigating, arrived }

/// Directions: picks a destination, gets a route, follows the car along it, and finds a new
/// route when the car leaves it. Can also pretend to drive the route (Settings), for trying it
/// out without a GPS.
class NavService extends ChangeNotifier {
  NavService({
    required this.gps,
    RoutePlanner? router,
    PlaceSearch? search,
    NavStore? store,
    this.offRouteMetres = 50,
    this.rerouteAfter = 3,
  }) : router = router ?? NoRouter(),
       places = search ?? NoPlaceSearch(),
       _store = store ?? MemoryNavStore() {
    gps.addListener(_onGps);
    _load();
  }

  final GpsService gps;
  final RoutePlanner router;
  final PlaceSearch places;
  final NavStore _store;

  /// How far from the route counts as off it, and for how many GPS updates in a row.
  final double offRouteMetres;
  final int rerouteAfter;

  NavState state = NavState.idle;
  Place? destination;
  NavRoute? route;
  RouteProgress? progress;

  /// Working out a route right now.
  bool routing = false;

  /// Why the last route couldn't be had (shown on the map).
  String? error;

  /// Recent destinations, newest first.
  final List<Place> recents = [];

  /// The last place the car was (or the map was centred on), kept so the map opens there.
  LatLng? lastKnown;

  bool _simulate = false;
  bool _simulateSet = false; // changed before the saved setting was read
  GpsFix? _simFix;
  Timer? _simTimer;
  double _simAlong = 0;
  int _offCount = 0;
  DateTime? _lastReroute;
  Timer? _arrivedTimer;
  bool _disposed = false;

  /// Where the car is: the GPS, or the pretend drive.
  GpsFix? get position => _simulate && state == NavState.navigating ? _simFix : gps.fix;

  /// Pretend to drive along the route (for trying navigation without a GPS).
  bool get simulate => _simulate;
  set simulate(bool on) {
    _simulateSet = true;
    if (_simulate == on) return;
    _simulate = on;
    if (!on) _stopSim();
    if (on && state == NavState.navigating) _startSim();
    _save();
    notifyListeners();
  }

  Future<void> _load() async {
    final d = await _store.load();
    if (_disposed) return;
    // (Anything picked while loading stays first.)
    for (final r in (d['recents'] as List?) ?? const []) {
      final p = Place.fromJson(r);
      if (p != null && !recents.any((x) => x.sameAs(p))) recents.add(p);
    }
    final last = Place.fromJson(d['last']);
    lastKnown ??= last?.at;
    if (!_simulateSet) _simulate = d['simulate'] == true;
    notifyListeners();
  }

  void _save() {
    _store.save({
      'recents': [for (final p in recents.take(20)) p.toJson()],
      if (lastKnown != null) 'last': Place('', lastKnown!).toJson(),
      'simulate': _simulate,
    });
  }

  /// Gets a route to [to] and shows it (not started yet). Starts from the car, or from [from]
  /// when there's no GPS position (the middle of the map).
  Future<void> preview(Place to, {LatLng? from}) async {
    _stopSim();
    _arrivedTimer?.cancel();
    destination = to;
    route = null;
    progress = null;
    error = null;
    state = NavState.preview;
    _remember(to);
    notifyListeners();
    await _fetch(from: from);
  }

  /// Starts turn-by-turn directions on the previewed route.
  void start() {
    if (route == null) return;
    state = NavState.navigating;
    _offCount = 0;
    if (_simulate) _startSim();
    _update();
    notifyListeners();
  }

  /// Ends directions (or closes the preview).
  void stop() {
    _stopSim();
    _arrivedTimer?.cancel();
    state = NavState.idle;
    destination = null;
    route = null;
    progress = null;
    error = null;
    routing = false;
    notifyListeners();
  }

  void forget(Place p) {
    recents.removeWhere((r) => r.sameAs(p));
    _save();
    notifyListeners();
  }

  void _remember(Place p) {
    recents.removeWhere((r) => r.sameAs(p));
    recents.insert(0, p);
    if (recents.length > 20) recents.removeLast();
    _save();
  }

  Future<void> _fetch({LatLng? from}) async {
    final dest = destination;
    final start = position?.at ?? from ?? lastKnown;
    if (dest == null) return;
    if (start == null) {
      error = 'No GPS position yet.';
      notifyListeners();
      return;
    }
    routing = true;
    notifyListeners();
    try {
      final r = await router.route(start, dest.at, heading: position?.heading);
      if (_disposed || destination != dest) return;
      route = r;
      error = null;
      _offCount = 0;
      if (state == NavState.navigating) {
        if (_simulate) _startSim();
        _update();
      }
    } catch (e) {
      if (_disposed || destination != dest) return;
      error = e is NavUnavailable ? e.message : 'Couldn\'t find a route there.';
      if (kDebugMode && e is! NavUnavailable) debugPrint('Route: $e');
    } finally {
      if (!_disposed && destination == dest) {
        routing = false;
        notifyListeners();
      }
    }
  }

  void _onGps() {
    final f = gps.fix;
    if (f != null && !(_simulate && state == NavState.navigating)) lastKnown = f.at;
    if (state == NavState.navigating && !_simulate) _update();
    notifyListeners();
  }

  /// Moves the car along the route, and finds a new one when it has left it for a while.
  void _update() {
    final r = route, pos = position;
    if (r == null || pos == null || state != NavState.navigating) return;
    final p = RouteProgress.locate(r, pos.at, from: progress?.segment ?? 0);
    progress = p;
    if (p.remainingMetres < 30 || (destination != null && metresBetween(pos.at, destination!.at) < 25)) {
      _arrive();
      return;
    }
    if (p.offRoute > offRouteMetres) {
      _offCount++;
      final now = DateTime.now();
      final recent = _lastReroute != null && now.difference(_lastReroute!) < const Duration(seconds: 10);
      if (_offCount >= rerouteAfter && !routing && !recent) {
        _lastReroute = now;
        _fetch();
      }
    } else {
      _offCount = 0;
    }
  }

  void _arrive() {
    _stopSim();
    state = NavState.arrived;
    notifyListeners();
    // The "You have arrived" card goes away by itself.
    _arrivedTimer?.cancel();
    _arrivedTimer = Timer(const Duration(seconds: 20), () {
      if (state == NavState.arrived) stop();
    });
  }

  // Pretend drive: one step a second at each stretch's own speed.
  void _startSim() {
    _stopSim();
    final r = route;
    if (r == null) return;
    _simAlong = progress?.along ?? 0;
    _simStep(r, 0);
    _simTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (route != r) return;
      _simStep(r, 1);
      _update();
      notifyListeners();
    });
  }

  void _simStep(NavRoute r, double seconds) {
    // Speed of the stretch the car is on.
    var speed = 13.0;
    for (final m in r.maneuvers) {
      if (r.along[m.end] >= _simAlong && m.seconds > 0) {
        speed = m.metres / m.seconds;
        break;
      }
    }
    _simAlong = min(r.along.last, _simAlong + speed * seconds);
    var i = 0;
    while (i < r.shape.length - 2 && r.along[i + 1] < _simAlong) {
      i++;
    }
    final a = r.shape[i], b = r.shape[i + 1];
    final seg = r.along[i + 1] - r.along[i];
    final t = seg > 0 ? ((_simAlong - r.along[i]) / seg).clamp(0.0, 1.0) : 0.0;
    final at = LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t);
    _simFix = GpsFix(at, speed: speed, heading: bearing(a, b), time: DateTime.now());
    lastKnown = at;
  }

  void _stopSim() {
    _simTimer?.cancel();
    _simTimer = null;
    _simFix = null;
  }

  /// Remembers where the map was left when there's no GPS (so it opens there next time).
  void mapMoved(LatLng centre) {
    if (gps.fix != null) return;
    lastKnown = centre;
  }

  /// Saves the last position (called now and then, and when the app closes).
  void saveNow() => _save();

  @override
  void dispose() {
    _disposed = true;
    _save();
    gps.removeListener(_onGps);
    _stopSim();
    _arrivedTimer?.cancel();
    super.dispose();
  }
}
