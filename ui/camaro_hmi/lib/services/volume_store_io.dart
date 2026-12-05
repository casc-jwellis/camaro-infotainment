import 'dart:convert';
import 'dart:io';

import 'volume_memory.dart';

/// ~/.config/camaro-hmi/`name`.json (in memory under `flutter test`).
VolumeStore createVolumeStore([String name = 'volume']) {
  final env = Platform.environment;
  if (env['FLUTTER_TEST'] == 'true') return MemoryVolumeStore();
  final config = env['XDG_CONFIG_HOME'] ?? '${env['HOME'] ?? '.'}/.config';
  return FileVolumeStore(File('$config/camaro-hmi/$name.json'));
}

class FileVolumeStore implements VolumeStore {
  FileVolumeStore(this.file);
  final File file;

  @override
  Future<Map<String, double>> load() async {
    if (!await file.exists()) return {};
    final j = jsonDecode(await file.readAsString());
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
