import 'dart:convert';
import 'dart:io';

import 'volume_memory.dart';

/// ~/.config/camaro-hmi/`name`.json (in memory under `flutter test`).
VolumeStore createVolumeStore([String name = 'volume']) {
  final env = Platform.environment;
  if (env['FLUTTER_TEST'] == 'true') return MemoryVolumeStore();
  final config = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
  // (The settings file was called audio.json before brightness and the knob click joined it.)
  return FileVolumeStore(
    File('$config/camaro-hmi/$name.json'),
    fallback: name == 'settings' ? File('$config/camaro-hmi/audio.json') : null,
  );
}

class FileVolumeStore implements VolumeStore {
  FileVolumeStore(this.file, {this.fallback});
  final File file;

  /// Read instead when [file] doesn't exist yet (an older name).
  final File? fallback;

  @override
  Future<Map<String, double>> load() async {
    final f = await file.exists() ? file : fallback;
    if (f == null || !await f.exists()) return {};
    final j = jsonDecode(await f.readAsString());
    if (j is! Map) return {};
    return {
      for (final e in j.entries)
        if (e.value is num) '${e.key}': (e.value as num).toDouble().clamp(0.0, 1.0),
    };
  }

  @override
  Future<void> save(Map<String, double> volumes) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(volumes));
    await tmp.rename(file.path); // never a half-written file
  }
}
