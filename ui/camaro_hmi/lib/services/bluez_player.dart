import 'dart:async';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

/// Talks to BlueZ (the Linux Bluetooth stack) over D-Bus to follow and control music playing on a
/// connected phone (AVRCP). Works the same on Raspberry Pi OS and AGL.
///
/// BlueZ objects used:
///  * org.bluez.Device1         – phone name, connected state
///  * org.bluez.MediaPlayer1    – Track (Title/Artist/Album/Duration), Status, Position; Play/Pause/Next/Previous
///  * org.bluez.MediaTransport1 – A2DP stream; Volume 0..127 (AVRCP absolute volume)
class BluezPlayer extends ChangeNotifier {
  BluezPlayer({DBusClient? client}) : _bus = client ?? DBusClient.system();

  static const _bluez = 'org.bluez';
  static const _devIf = 'org.bluez.Device1';
  static const _playerIf = 'org.bluez.MediaPlayer1';
  static const _transportIf = 'org.bluez.MediaTransport1';

  final DBusClient _bus;
  final _objects = <DBusObjectPath, Map<String, Map<String, DBusValue>>>{};
  StreamSubscription<DBusSignal>? _signals;
  bool _started = false;

  /// Last error talking to BlueZ (null when fine). Shown in the UI to help bench debugging.
  String? error;

  // Current state, recomputed from [_objects] on every change.
  DBusObjectPath? playerPath;
  DBusObjectPath? transportPath;
  String? deviceName;
  String status = 'stopped'; // playing, stopped, paused, forward-seek, reverse-seek, error
  String title = '';
  String artist = '';
  String album = '';
  int durationMs = 0;
  int _positionMs = 0;
  DateTime _positionAt = DateTime.now();

  // Set when "previous" restarted the song: phones often don't report the jump back to 0, so
  // BlueZ keeps the old position. Holds until BlueZ reports a different position or track.
  ({int staleMs, String title})? _restarted;
  int? volume; // 0..127, null if the transport doesn't report it

  bool get available => playerPath != null;
  bool get playing => status == 'playing';

  /// Position, advanced locally while playing (BlueZ only reports it on changes).
  int get positionMs {
    if (!playing) return _positionMs;
    final p = _positionMs + DateTime.now().difference(_positionAt).inMilliseconds;
    return durationMs > 0 && p > durationMs ? durationMs : p;
  }

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final manager = DBusRemoteObjectManager(_bus, name: _bluez, path: DBusObjectPath('/'));
      _signals = manager.signals.listen(_onSignal, onError: (Object e) => _fail(e));
      _objects
        ..clear()
        ..addAll(await manager.getManagedObjects());
      error = null;
      _recompute();
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    error = 'Bluetooth unavailable: $e';
    debugPrint(error);
    notifyListeners();
  }

  void _onSignal(DBusSignal s) {
    if (s is DBusObjectManagerInterfacesAddedSignal) {
      final ifaces = _objects.putIfAbsent(s.changedPath, () => {});
      s.interfacesAndProperties.forEach((iface, props) => ifaces[iface] = Map.of(props));
    } else if (s is DBusObjectManagerInterfacesRemovedSignal) {
      final ifaces = _objects[s.changedPath];
      if (ifaces != null) {
        for (final i in s.interfaces) {
          ifaces.remove(i);
        }
        if (ifaces.isEmpty) _objects.remove(s.changedPath);
      }
    } else if (s is DBusPropertiesChangedSignal) {
      final props = _objects[s.path]?[s.propertiesInterface];
      if (props == null) return;
      props.addAll(s.changedProperties);
      if (s.propertiesInterface == _playerIf && s.changedProperties.containsKey('Position')) {
        _positionSignal = true; // the phone reported its position: trust it, even if unchanged
      }
    } else {
      return;
    }
    _recompute();
  }

  void _recompute() {
    // Pick a player whose device is connected; prefer one that is playing.
    DBusObjectPath? best;
    var bestScore = -1;
    for (final e in _objects.entries) {
      final p = e.value[_playerIf];
      if (p == null) continue;
      final dev = _devicePropsFor(p);
      if (dev != null && dev['Connected']?.asBoolean() == false) continue;
      final score = p['Status']?.asString() == 'playing' ? 1 : 0;
      if (score > bestScore) {
        best = e.key;
        bestScore = score;
      }
    }

    final prevStatus = status;
    final prevTitle = title, prevDuration = durationMs;
    playerPath = best;
    if (best == null) {
      deviceName = _connectedDeviceName();
      status = 'stopped';
      title = artist = album = '';
      durationMs = _positionMs = 0;
      transportPath = null;
      volume = null;
      notifyListeners();
      return;
    }

    final p = _objects[best]![_playerIf]!;
    final dev = _devicePropsFor(p);
    deviceName = dev?['Alias']?.asString() ?? dev?['Name']?.asString() ?? _connectedDeviceName();
    status = p['Status']?.asString() ?? 'stopped';
    final track = p['Track'] != null ? p['Track']!.asStringVariantDict() : const <String, DBusValue>{};
    title = _str(track['Title']);
    artist = _str(track['Artist']);
    album = _str(track['Album']);
    durationMs = _int(track['Duration']);
    final reported = _int(p['Position']);
    final r = _restarted;
    if (r != null && !_positionSignal && reported == r.staleMs && title == r.title) {
      if (status != prevStatus) {
        // Keep our own count across play/pause.
        if (prevStatus == 'playing') _positionMs += DateTime.now().difference(_positionAt).inMilliseconds;
        _positionAt = DateTime.now();
      }
    } else {
      _restarted = null;
      final changed = _positionSignal || reported != _reported || title != prevTitle || durationMs != prevDuration;
      if (changed || status != prevStatus) {
        _positionMs = reported;
        _positionAt = DateTime.now();
      }
    }
    _reported = reported;
    _positionSignal = false;

    // The A2DP transport for the same phone carries the volume. A phone can have several
    // transports (music, calls); prefer the one that's streaming and has a volume.
    final devPath = p['Device']?.asObjectPath();
    transportPath = null;
    var bestT = -1;
    for (final e in _objects.entries) {
      final t = e.value[_transportIf];
      if (t == null || t['Volume'] == null) continue;
      if (devPath != null && t['Device']?.asObjectPath() != devPath) continue;
      final state = t['State']?.asString();
      final score = state == 'active' ? 2 : (state == 'pending' ? 1 : 0);
      if (score > bestT) {
        bestT = score;
        transportPath = e.key;
      }
    }
    // While a slider drag is being sent, keep showing the dragged value.
    if (_pendingVolume == null) {
      volume = transportPath == null ? null : _int(_objects[transportPath]![_transportIf]!['Volume']);
    }
    notifyListeners();
  }

  Map<String, DBusValue>? _devicePropsFor(Map<String, DBusValue> player) {
    final path = player['Device']?.asObjectPath();
    return path == null ? null : _objects[path]?[_devIf];
  }

  String? _connectedDeviceName() {
    for (final ifaces in _objects.values) {
      final d = ifaces[_devIf];
      if (d != null && d['Connected']?.asBoolean() == true) {
        return d['Alias']?.asString() ?? d['Name']?.asString();
      }
    }
    return null;
  }

  static String _str(DBusValue? v) {
    if (v == null) return '';
    if (v is DBusVariant) return _str(v.value);
    return v is DBusString ? v.value : '';
  }

  static int _int(DBusValue? v) {
    if (v == null) return 0;
    if (v is DBusVariant) return _int(v.value);
    if (v is DBusUint32) return v.value;
    if (v is DBusUint16) return v.value;
    if (v is DBusInt32) return v.value;
    if (v is DBusUint64) return v.value;
    if (v is DBusInt64) return v.value;
    if (v is DBusByte) return v.value;
    return 0;
  }

  Future<void> _call(String method) async {
    final path = playerPath;
    if (path == null) return;
    try {
      await _bus.callMethod(
        destination: _bluez,
        path: path,
        interface: _playerIf,
        name: method,
        replySignature: DBusSignature(''),
      );
    } catch (e) {
      debugPrint('BlueZ $method failed: $e');
    }
  }

  Future<void> play() => _call('Play');
  Future<void> pause() => _call('Pause');
  Future<void> next() => _call('Next');

  /// Previous track, or (like the phone does after the first few seconds) back to the start of
  /// this one. The progress bar is reset straight away, as the phone may not report the restart.
  Future<void> previous() async {
    if (positionMs > _restartAfterMs && title.isNotEmpty) {
      _restarted = (staleMs: _reported, title: title);
      _positionMs = 0;
      _positionAt = DateTime.now();
      notifyListeners();
    }
    await _call('Previous');
  }

  /// Phones go back to the start of the song when past this; before it, to the previous track
  /// (which reports its own position).
  static const _restartAfterMs = 3000;
  int _reported = 0; // the position BlueZ last reported
  bool _positionSignal = false;

  int? _pendingVolume;
  bool _volumeBusy = false;
  bool _volumeErrorLogged = false;

  /// AVRCP absolute volume on the phone, 0..127. Slider drags are coalesced: one request in flight
  /// at a time, at most every 150 ms, always ending on the latest value.
  Future<void> setVolume(int v) async {
    if (transportPath == null) return;
    volume = v.clamp(0, 127);
    _pendingVolume = volume;
    notifyListeners();
    if (!_volumeBusy) await _sendVolume();
  }

  Future<void> _sendVolume() async {
    _volumeBusy = true;
    while (_pendingVolume != null) {
      final v = _pendingVolume!;
      final path = transportPath;
      if (path == null) break;
      try {
        await DBusRemoteObject(_bus, name: _bluez, path: path).setProperty(_transportIf, 'Volume', DBusUint16(v));
      } catch (e) {
        // Some phones/BlueZ versions report an error even though the volume changed; log once.
        if (!_volumeErrorLogged) {
          _volumeErrorLogged = true;
          debugPrint('BlueZ volume: $e (further volume errors not shown)');
        }
      }
      if (_pendingVolume == v) _pendingVolume = null;
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    _pendingVolume = null;
    _volumeBusy = false;
  }

  @override
  void dispose() {
    _signals?.cancel();
    _bus.close();
    super.dispose();
  }
}
