import 'dart:convert';
import 'dart:io';

import 'gps.dart';
import 'gpsd.dart';
import 'nav_http.dart';
import 'navigation.dart';

bool get _real => Platform.isLinux && Platform.environment['FLUTTER_TEST'] != 'true';

String get _home => Platform.environment['HOME'] ?? '.';

/// The GPS through gpsd on Linux.
GpsService createGps() => _real ? GpsdGps() : NoGps();

/// Directions and search from the Pi's services (nav/install-nav.sh); recent destinations kept
/// in ~/.config/camaro-hmi/nav.json.
NavService createNavService(GpsService gps) {
  if (!_real) return NavService(gps: gps);
  final config = Platform.environment['XDG_CONFIG_HOME'] ?? '$_home/.config';
  return NavService(
    gps: gps,
    router: ValhallaRouter(),
    search: HttpPlaceSearch(),
    store: FileNavStore(File('$config/camaro-hmi/nav.json')),
  );
}

/// ~/maps/map.pmtiles (or CAMARO_MAPS/map.pmtiles), if it's there.
String? mapFile() {
  if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
  final dir = Platform.environment['CAMARO_MAPS'] ?? '$_home/maps';
  final f = File('$dir/map.pmtiles');
  return f.existsSync() ? f.path : null;
}

class FileNavStore implements NavStore {
  FileNavStore(this.file);
  final File file;

  @override
  Future<Map<String, Object?>> load() async {
    try {
      final j = jsonDecode(await file.readAsString());
      return j is Map<String, Object?> ? j : {};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> save(Map<String, Object?> data) async {
    try {
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(data));
      await tmp.rename(file.path); // never a half-written file
    } catch (_) {}
  }
}
