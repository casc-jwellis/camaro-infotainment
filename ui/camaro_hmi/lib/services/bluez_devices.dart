import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

/// Watches BlueZ for the connected phone: its name and battery level (org.bluez.Battery1, which
/// PipeWire fills in from the phone's hands-free battery reports).
class BluezDevices extends ChangeNotifier {
  BluezDevices({DBusClient? client}) : _bus = client ?? DBusClient.system();

  static const _devIf = 'org.bluez.Device1';
  static const _batteryIf = 'org.bluez.Battery1';
  static const _hfpAgUuid = '0000111f-0000-1000-8000-00805f9b34fb'; // phone side of hands-free

  final DBusClient _bus;
  final _objects = <DBusObjectPath, Map<String, Map<String, DBusValue>>>{};
  StreamSubscription<DBusSignal>? _signals;

  String? phoneName;

  /// The connected phone's Bluetooth address (for contacts over PBAP).
  String? phoneAddress;
  int? batteryPercent;

  /// The connected phone's BlueZ object, and whether it offers hands-free calling.
  DBusObjectPath? phonePath;
  bool phoneHasHandsFree = false;

  /// Asks the phone to open its hands-free (calling) link. Phones sometimes reconnect with music
  /// only; this is the same as `bluetoothctl connect <phone> 0000111f-...`.
  Future<void> connectHandsFree() async {
    final path = phonePath;
    if (path == null || !phoneHasHandsFree) return;
    try {
      await _bus.callMethod(
        destination: 'org.bluez',
        path: path,
        interface: _devIf,
        name: 'ConnectProfile',
        values: [const DBusString(_hfpAgUuid)],
        replySignature: DBusSignature(''),
      );
      debugPrint('Asked $phoneName for the hands-free link');
    } catch (e) {
      debugPrint('Hands-free connect failed: $e');
    }
  }

  Future<void> start() async {
    try {
      final manager = DBusRemoteObjectManager(_bus, name: 'org.bluez', path: DBusObjectPath('/'));
      _signals = manager.signals.listen(_onSignal, onError: (Object _) {});
      _objects.addAll(await manager.getManagedObjects());
      _recompute();
    } catch (e) {
      debugPrint('BlueZ devices unavailable: $e');
    }
  }

  void _onSignal(DBusSignal s) {
    if (s is DBusObjectManagerInterfacesAddedSignal) {
      final ifaces = _objects.putIfAbsent(s.changedPath, () => {});
      s.interfacesAndProperties.forEach((i, p) => ifaces[i] = Map.of(p));
    } else if (s is DBusObjectManagerInterfacesRemovedSignal) {
      final ifaces = _objects[s.changedPath];
      if (ifaces == null) return;
      for (final i in s.interfaces) {
        ifaces.remove(i);
      }
      if (ifaces.isEmpty) _objects.remove(s.changedPath);
    } else if (s is DBusPropertiesChangedSignal) {
      final props = _objects[s.path]?[s.propertiesInterface];
      if (props == null) return;
      props.addAll(s.changedProperties);
    } else {
      return;
    }
    _recompute();
  }

  void _recompute() {
    Map<String, Map<String, DBusValue>>? best;
    DBusObjectPath? bestPath;
    var bestScore = -1;
    for (final entry in _objects.entries) {
      final ifaces = entry.value;
      final d = ifaces[_devIf];
      if (d == null || d['Connected']?.asBoolean() != true) continue;
      final uuids = d['UUIDs'] != null ? d['UUIDs']!.asStringArray().toList() : const <String>[];
      final score = uuids.contains(_hfpAgUuid) ? 1 : 0;
      if (score > bestScore) {
        bestScore = score;
        best = ifaces;
        bestPath = entry.key;
      }
    }
    final d = best?[_devIf];
    final name = d == null ? null : (d['Alias']?.asString() ?? d['Name']?.asString());
    final bat = best?[_batteryIf]?['Percentage'];
    final pct = bat is DBusByte ? bat.value : null;
    final address = d?['Address']?.asString();
    phonePath = bestPath;
    phoneHasHandsFree = bestScore == 1;
    if (name != phoneName || pct != batteryPercent || address != phoneAddress) {
      phoneName = name;
      phoneAddress = address;
      batteryPercent = pct;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _signals?.cancel();
    _bus.close();
    super.dispose();
  }
}
