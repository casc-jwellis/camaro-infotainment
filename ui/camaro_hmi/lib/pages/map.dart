import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_map_tiles_pmtiles/vector_map_tiles_pmtiles.dart';

import '../services/hmi.dart';
import '../services/nav_factory.dart';
import '../services/navigation.dart';
import '../services/route.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/keyboard.dart';
import '../widgets/map_theme.dart';

/// Offline map with directions: search for a place, see the route, then turn-by-turn.
class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

/// The map picture, loaded once and kept while the app runs (opening the file takes a moment).
Future<PmTilesVectorTileProvider?>? _tiles;

Future<PmTilesVectorTileProvider?> _loadTiles() {
  final file = mapFile();
  if (file == null) return Future.value(null);
  return PmTilesVectorTileProvider.fromSource(file).then<PmTilesVectorTileProvider?>((p) => p).catchError((Object e) {
    debugPrint('Map: $file: $e');
    return null;
  });
}

final _theme = buildMapTheme();

// Where the map opens with no GPS and nothing remembered: the middle of the US.
const _usCentre = LatLng(39.5, -98.35);

class _MapPageState extends State<MapPage> {
  final _map = MapController();
  bool _ready = false;
  bool _follow = true;
  bool _searching = false;
  late NavService _nav;
  NavState? _lastState;
  NavRoute? _lastRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _nav = Hmi.of(context).nav;
    _tiles ??= _loadTiles();
    _nav.removeListener(_onNav);
    _nav.addListener(_onNav);
  }

  @override
  void dispose() {
    _nav.removeListener(_onNav);
    final c = _ready ? _map.camera.center : null;
    if (c != null) _nav.mapMoved(c);
    _nav.saveNow();
    super.dispose();
  }

  void _onNav() {
    if (!_ready || !mounted) return;
    // A new route to look at: show all of it.
    if (_nav.state == NavState.preview && _nav.route != null && _nav.route != _lastRoute) {
      _follow = false;
      _map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(_nav.route!.shape),
          padding: const EdgeInsets.fromLTRB(60, 60, 140, 170),
        ),
      );
    }
    // Directions started: follow the car, close in.
    if (_nav.state == NavState.navigating && _lastState != NavState.navigating) {
      _follow = true;
      _map.move(_nav.position?.at ?? _map.camera.center, max(_map.camera.zoom, 16));
    }
    _lastState = _nav.state;
    _lastRoute = _nav.route;
    final pos = _nav.position?.at;
    if (_follow && pos != null) _map.move(pos, _map.camera.zoom);
  }

  void _recentre() {
    setState(() => _follow = true);
    final pos = _nav.position?.at;
    if (pos != null) _map.move(pos, max(_map.camera.zoom, 14));
  }

  void _zoom(double by) => _map.move(_map.camera.center, (_map.camera.zoom + by).clamp(3.0, 18.0));

  void _go(Place p) {
    setState(() => _searching = false);
    _nav.preview(p, from: _ready ? _map.camera.center : null);
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    if (_searching) {
      return _SearchPanel(
        nav: _nav,
        near: _nav.position?.at ?? (_ready ? _map.camera.center : _nav.lastKnown),
        onPick: _go,
        onClose: () => setState(() => _searching = false),
      );
    }
    return ListenableBuilder(
      listenable: _nav,
      builder: (context, _) {
        final nav = _nav;
        final pos = nav.position;
        final route = nav.route;
        return ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              FutureBuilder<PmTilesVectorTileProvider?>(
                future: _tiles,
                builder: (context, tiles) => FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: pos?.at ?? nav.lastKnown ?? _usCentre,
                    initialZoom: pos != null || nav.lastKnown != null ? 14 : 4,
                    minZoom: 3,
                    maxZoom: 18,
                    backgroundColor: const Color(0xFF1C1E22),
                    // North up: the map doesn't turn (labels stay readable).
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                    onMapReady: () {
                      _ready = true;
                      _onNav();
                    },
                    onPositionChanged: (camera, gesture) {
                      if (gesture && _follow) setState(() => _follow = false);
                    },
                    // Hold a spot on the map to go there.
                    onLongPress: (_, at) => _go(Place('Dropped pin', at, kind: 'pin')),
                  ),
                  children: [
                    if (tiles.data != null)
                      VectorTileLayer(
                        theme: _theme,
                        tileProviders: TileProviders({'protomaps': tiles.data!}),
                        // The tiles come from a file on the Pi already, so the cache is only for this
                        // run: it's emptied at start-up, and a new map file shows after a restart.
                        fileCacheTtl: Duration.zero,
                        // Draw the map shapes directly. The default (draw each tile to a picture
                        // first) left blocks of land colour over roads on the real US map.
                        layerMode: VectorTileLayerMode.vector,
                        fileCacheMaximumSizeInBytes: 64 << 20,
                      ),
                    if (route != null)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            // While driving, only what's still ahead.
                            points: nav.state == NavState.navigating && nav.progress != null
                                ? [nav.progress!.snapped, ...route.shape.skip(nav.progress!.segment + 1)]
                                : route.shape,
                            strokeWidth: 8,
                            color: accent,
                            borderStrokeWidth: 2,
                            borderColor: Colors.black54,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (nav.destination != null)
                          Marker(
                            point: nav.destination!.at,
                            width: 44,
                            height: 44,
                            alignment: Alignment.topCenter,
                            child: Icon(Icons.place_rounded, size: 44, color: accent),
                          ),
                        if (pos != null)
                          Marker(
                            point: pos.at,
                            width: 40,
                            height: 40,
                            child: _CarMarker(heading: pos.heading, accent: accent),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              // Top: the next turn while driving, otherwise what's missing (map, GPS).
              Positioned(
                left: 12,
                top: 12,
                right: 96,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (nav.state == NavState.navigating && route != null && nav.progress != null)
                      _TurnBanner(route: route, progress: nav.progress!, accent: accent, rerouting: nav.routing)
                    else
                      FutureBuilder<PmTilesVectorTileProvider?>(
                        future: _tiles,
                        builder: (context, tiles) => Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (tiles.connectionState == ConnectionState.done && tiles.data == null)
                              const _Chip(icon: Icons.map_outlined, text: 'No offline map installed'),
                            if (pos == null)
                              _Chip(
                                icon: Icons.gps_off_rounded,
                                text: !nav.gps.hasReceiver
                                    ? 'No GPS'
                                    : 'Finding satellites (${nav.gps.satellites})',
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              // Right: search, re-centre, zoom.
              Positioned(
                right: 12,
                top: 12,
                bottom: 12,
                child: Column(
                  children: [
                    _RoundButton(icon: Icons.search_rounded, tooltip: 'Search', onTap: () => setState(() => _searching = true)),
                    const Spacer(),
                    if (!_follow && pos != null) ...[
                      _RoundButton(icon: Icons.my_location_rounded, tooltip: 'Follow the car', onTap: _recentre),
                      const SizedBox(height: 10),
                    ],
                    _RoundButton(icon: Icons.add_rounded, tooltip: 'Zoom in', onTap: () => _zoom(1)),
                    const SizedBox(height: 10),
                    _RoundButton(icon: Icons.remove_rounded, tooltip: 'Zoom out', onTap: () => _zoom(-1)),
                  ],
                ),
              ),
              // Bottom: the route preview, the trip while driving, or arrival.
              if (nav.state != NavState.idle)
                Positioned(left: 12, right: 96, bottom: 12, child: _TripCard(nav: nav, accent: accent)),
            ],
          ),
        );
      },
    );
  }
}

class _CarMarker extends StatelessWidget {
  const _CarMarker({required this.heading, required this.accent});
  final double? heading;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: accent,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6)],
    ),
    child: heading == null
        ? null
        : Transform.rotate(
            angle: heading! * pi / 180,
            child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 22),
          ),
  );
}

/// The arrow for an instruction.
IconData maneuverIcon(int type) => switch (type) {
  ManeuverType.slightRight => Icons.turn_slight_right_rounded,
  ManeuverType.right => Icons.turn_right_rounded,
  ManeuverType.sharpRight => Icons.turn_sharp_right_rounded,
  ManeuverType.uturnRight => Icons.u_turn_right_rounded,
  ManeuverType.uturnLeft => Icons.u_turn_left_rounded,
  ManeuverType.sharpLeft => Icons.turn_sharp_left_rounded,
  ManeuverType.left => Icons.turn_left_rounded,
  ManeuverType.slightLeft => Icons.turn_slight_left_rounded,
  ManeuverType.rampRight || ManeuverType.exitRight => Icons.ramp_right_rounded,
  ManeuverType.rampLeft || ManeuverType.exitLeft => Icons.ramp_left_rounded,
  ManeuverType.stayRight => Icons.fork_right_rounded,
  ManeuverType.stayLeft => Icons.fork_left_rounded,
  ManeuverType.merge || ManeuverType.mergeRight || ManeuverType.mergeLeft => Icons.merge_rounded,
  ManeuverType.roundaboutEnter || ManeuverType.roundaboutExit => Icons.roundabout_right_rounded,
  ManeuverType.ferryEnter || ManeuverType.ferryExit => Icons.directions_boat_rounded,
  ManeuverType.destination ||
  ManeuverType.destinationRight ||
  ManeuverType.destinationLeft => Icons.flag_rounded,
  _ => Icons.straight_rounded,
};

/// The next turn: arrow, distance, and the street to take.
class _TurnBanner extends StatelessWidget {
  const _TurnBanner({required this.route, required this.progress, required this.accent, required this.rerouting});
  final NavRoute route;
  final RouteProgress progress;
  final Color accent;
  final bool rerouting;

  @override
  Widget build(BuildContext context) {
    final m = route.maneuvers[progress.next];
    final onAccent = accent.computeLuminance() > 0.45 ? Colors.black : Colors.white;
    final street = m.streets.isNotEmpty ? m.streets.first : m.instruction;
    return Material(
      color: accent,
      borderRadius: BorderRadius.circular(18),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 20, 10),
        child: rerouting
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: onAccent)),
                  const SizedBox(width: 16),
                  Text('Finding a new route…', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: onAccent)),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(maneuverIcon(m.type), size: 64, color: onAccent),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          fmtDistance(progress.toNext),
                          style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: onAccent, height: 1.1),
                        ),
                        Text(
                          [if (m.exit != null) 'Exit ${m.exit}', street].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: onAccent),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Bottom card: route preview (Go), the trip (arrival time, End), or "You have arrived".
class _TripCard extends StatelessWidget {
  const _TripCard({required this.nav, required this.accent});
  final NavService nav;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final dest = nav.destination;
    final route = nav.route;
    final p = nav.progress;
    Widget body;
    List<Widget> buttons;
    switch (nav.state) {
      case NavState.preview:
        final title = Text(
          dest?.name ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        );
        final String line;
        if (nav.routing) {
          line = 'Finding a route…';
        } else if (nav.error != null) {
          line = nav.error!;
        } else if (route != null) {
          line = '${fmtTripTime(route.seconds)} · ${fmtDistance(route.metres)}';
        } else {
          line = '';
        }
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            title,
            if (dest != null && dest.detail.isNotEmpty)
              Text(dest.detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, color: HmiColors.textDim)),
            const SizedBox(height: 4),
            Text(
              line,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: nav.error != null ? HmiColors.warn : HmiColors.text,
              ),
            ),
          ],
        );
        buttons = [
          _CardButton(label: 'Cancel', onTap: nav.stop),
          const SizedBox(width: 10),
          _CardButton(
            label: nav.simulate ? 'Go (demo)' : 'Go',
            icon: Icons.navigation_rounded,
            color: HmiColors.ok,
            onTap: route == null || nav.routing ? null : nav.start,
          ),
        ];
      case NavState.navigating:
        final left = p?.remainingSeconds ?? route?.seconds ?? 0;
        final arrive = DateTime.now().add(Duration(seconds: left.round()));
        final at = fmtTime(arrive, use24h: hmi.app.use24h) + (hmi.app.use24h ? '' : ' ${amPm(arrive)}');
        body = Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(at, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                const Text('arrival', style: TextStyle(fontSize: 14, color: HmiColors.textDim)),
              ],
            ),
            const SizedBox(width: 24),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${fmtTripTime(left)} · ${fmtDistance(p?.remainingMetres ?? route?.metres ?? 0)}',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    dest?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: HmiColors.textDim),
                  ),
                ],
              ),
            ),
          ],
        );
        buttons = [_CardButton(label: 'End', color: HmiColors.danger, onTap: nav.stop)];
      case NavState.arrived:
        body = Row(
          children: [
            Icon(Icons.flag_rounded, size: 40, color: accent),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'You have arrived${dest == null || dest.kind == 'pin' ? '' : ' at ${dest.name}'}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
        buttons = [_CardButton(label: 'OK', onTap: nav.stop)];
      case NavState.idle:
        return const SizedBox.shrink();
    }
    return Material(
      color: HmiColors.surface.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(18),
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
        child: Row(
          children: [
            Expanded(child: body),
            const SizedBox(width: 12),
            ...buttons,
          ],
        ),
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.onTap, this.icon, this.color});
  final String label;
  final IconData? icon;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color ?? HmiColors.surfaceHi,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onTap,
      icon: icon == null ? null : Icon(icon, size: 26),
      label: Text(label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
    ),
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: HmiColors.surface.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 68, height: 68, child: Icon(icon, size: 32, color: HmiColors.text)),
      ),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: HmiColors.surface.withValues(alpha: 0.94),
    borderRadius: BorderRadius.circular(14),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: HmiColors.textDim),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(fontSize: 17, color: HmiColors.textDim)),
        ],
      ),
    ),
  );
}

/// Kinds of places with a button of their own ("gas near me").
const placeCategories = [
  ('Gas', Icons.local_gas_station_rounded, ['fuel']),
  ('Charging', Icons.ev_station_rounded, ['charging_station']),
  ('Food', Icons.restaurant_rounded, ['restaurant', 'fast_food']),
  ('Coffee', Icons.local_cafe_rounded, ['cafe']),
  ('Parking', Icons.local_parking_rounded, ['parking']),
  ('Hotels', Icons.hotel_rounded, ['hotel', 'motel']),
  ('Groceries', Icons.local_grocery_store_rounded, ['supermarket', 'convenience']),
  ('Auto', Icons.build_rounded, ['car_repair', 'car_parts', 'tyres']),
];

IconData placeIcon(String kind) {
  for (final (_, icon, kinds) in placeCategories) {
    if (kinds.contains(kind)) return icon;
  }
  return switch (kind) {
    'address' => Icons.home_rounded,
    'city' => Icons.location_city_rounded,
    'street' => Icons.add_road_rounded,
    'hospital' || 'clinic' => Icons.local_hospital_rounded,
    _ => Icons.place_rounded,
  };
}

/// Search: results (or recent places and categories) on the left, the keyboard on the right.
class _SearchPanel extends StatefulWidget {
  const _SearchPanel({required this.nav, required this.near, required this.onPick, required this.onClose});
  final NavService nav;
  final LatLng? near;
  final ValueChanged<Place> onPick;
  final VoidCallback onClose;

  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  String _query = '';
  String? _category;
  List<Place>? _results;
  String? _error;
  bool _busy = false;
  Timer? _debounce;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _type(String s) {
    setState(() {
      _query += s;
      _category = null;
    });
    _schedule();
  }

  void _delete() {
    setState(() {
      _query = _query.substring(0, _query.length - 1);
      _category = null;
    });
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    if (_query.trim().length < 2) {
      setState(() {
        _results = null;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(widget.nav.places.search(_query, near: widget.near)));
  }

  void _pickCategory(String label, List<String> kinds) {
    final near = widget.near;
    setState(() {
      _query = '';
      _category = label;
    });
    if (near == null) {
      setState(() => _error = 'No position yet: move the map to where to look.');
      return;
    }
    _run(widget.nav.places.nearby(kinds, near));
  }

  Future<void> _run(Future<List<Place>> search) async {
    final seq = ++_seq;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await search;
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = null;
        _busy = false;
        _error = e is NavUnavailable ? e.message : 'Search failed.';
      });
    }
  }

  String _distance(Place p) {
    final near = widget.near;
    if (near == null) return '';
    return fmtDistance(metresBetween(near, p.at));
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final showResults = _query.trim().length >= 2 || _category != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 9,
          child: Panel(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      IconButton(iconSize: 30, tooltip: 'Back to the map', icon: const Icon(Icons.arrow_back_rounded), onPressed: widget.onClose),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _category ?? (_query.isEmpty ? 'Where to?' : _query),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            color: _query.isEmpty && _category == null ? HmiColors.textDim : HmiColors.text,
                          ),
                        ),
                      ),
                      if (_busy) const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
                      if (_query.isNotEmpty || _category != null)
                        IconButton(
                          iconSize: 28,
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _query = '';
                            _category = null;
                            _results = null;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: _error != null
                      ? _message(_error!)
                      : showResults
                      ? _list(_results ?? const [], empty: _busy ? '' : 'Nothing found.')
                      : _start(accent),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 11,
          child: Panel(
            padding: const EdgeInsets.all(12),
            child: SearchKeyboard(onKey: _type, onDelete: _delete, empty: _query.isEmpty),
          ),
        ),
      ],
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, color: HmiColors.textDim)),
  );

  /// Before typing: kinds of places, then recent destinations.
  Widget _start(Color accent) {
    final recents = widget.nav.recents;
    return ListView(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, icon, kinds) in placeCategories)
                ActionChip(
                  avatar: Icon(icon, color: accent, size: 22),
                  label: Text(label, style: const TextStyle(fontSize: 17)),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  onPressed: () => _pickCategory(label, kinds),
                ),
            ],
          ),
        ),
        if (recents.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Text('Recent', style: TextStyle(fontSize: 15, color: HmiColors.textDim)),
          ),
        for (final p in recents) _row(p, icon: Icons.history_rounded),
      ],
    );
  }

  Widget _list(List<Place> places, {required String empty}) {
    if (places.isEmpty) return _message(empty);
    return ListView(children: [for (final p in places) _row(p)]);
  }

  Widget _row(Place p, {IconData? icon}) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => widget.onPick(p),
    child: SizedBox(
      height: 64,
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(icon ?? placeIcon(p.kind), color: HmiColors.textDim, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                if (p.detail.isNotEmpty)
                  Text(p.detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: HmiColors.textDim)),
              ],
            ),
          ),
          Text(_distance(p), style: const TextStyle(fontSize: 15, color: HmiColors.textDim)),
          const SizedBox(width: 12),
        ],
      ),
    ),
  );
}
