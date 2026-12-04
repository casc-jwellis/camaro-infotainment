import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'bluez_devices.dart';
import 'phone.dart';

/// Where to find the oFono-style telephony API.
class TelephonyEndpoint {
  const TelephonyEndpoint(this.label, this.connect, this.service, this.managerPath);

  final String label;
  final DBusClient Function() connect;
  final String service;
  final String managerPath;

  /// Raspberry Pi OS: PipeWire (1.4+) publishes calls on the session bus.
  static final pipewire = TelephonyEndpoint(
    'PipeWire',
    DBusClient.session,
    'org.pipewire.Telephony',
    '/org/pipewire/Telephony',
  );

  /// AGL (and PipeWire with bluez5.telephony.provide-ofono): oFono on the system bus.
  static final ofono = TelephonyEndpoint('oFono', DBusClient.system, 'org.ofono', '/');
}

/// Hands-free calls through the oFono D-Bus API (Manager / VoiceCallManager / VoiceCall), which
/// both PipeWire's telephony service and oFono itself implement.
class OfonoPhoneService extends PhoneService {
  OfonoPhoneService({
    required List<TelephonyEndpoint> endpoints,
    BluezDevices? devices,
    Future<void> Function(bool muted)? setMicMute,
    Duration retryEvery = const Duration(seconds: 5),
    Duration handsFreeCheckEvery = const Duration(seconds: 10),
  }) : _endpoints = endpoints,
       _devices = devices,
       _setMicMute = setMicMute ?? _wpctlMute,
       _retryEvery = retryEvery {
    _devices?.addListener(notifyListeners);
    _devices?.start();
    _connect();
    // The phone sometimes reconnects for music only. If it's connected but calling isn't there,
    // ask it for the hands-free link (what `bluetoothctl connect <phone> 0000111f-...` does).
    _handsFreeCheck = Timer.periodic(handsFreeCheckEvery, (_) {
      if (_endpoint != null && _modem == null && _devices?.phoneHasHandsFree == true) {
        unawaited(_devices!.connectHandsFree());
      }
    });
  }

  late final Timer _handsFreeCheck;

  static const _mgrIf = 'org.ofono.Manager';
  static const _modemIf = 'org.ofono.Modem';
  static const _vcmIf = 'org.ofono.VoiceCallManager';
  static const _callIf = 'org.ofono.VoiceCall';

  final List<TelephonyEndpoint> _endpoints;
  final BluezDevices? _devices;
  final Future<void> Function(bool muted) _setMicMute;
  final Duration _retryEvery;

  DBusClient? _bus;
  TelephonyEndpoint? _endpoint;
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _retry;
  bool _disposed = false;

  final _modems = <DBusObjectPath, Map<String, DBusValue>>{};
  DBusObjectPath? _modem;
  final _calls = <DBusObjectPath, _Call>{};

  /// Which telephony service is in use (for Settings / debugging), or null if none found yet.
  String? get backend => _endpoint?.label;

  // ---- PhoneService ----

  @override
  bool get connected => _modem != null;

  @override
  String get deviceName => _devices?.phoneName ?? 'Phone';

  @override
  double? get battery => _devices?.batteryPercent == null ? null : _devices!.batteryPercent! / 100;

  @override
  int? get signal => null; // not available over PipeWire's API

  @override
  bool muted = false;

  @override
  bool showCallScreen = false;

  @override
  final List<RecentCall> recents = [];

  @override
  String? get unavailableReason {
    if (_modem != null) return null;
    final name = _devices?.phoneName;
    if (name == null) return null;
    if (_endpoint == null) {
      return '$name is connected, but the hands-free calling service isn\'t running.\n'
          'On Raspberry Pi OS this needs PipeWire 1.4 or newer.';
    }
    return '$name is connected, but not for calls.\n'
        'On the phone, allow "Phone calls" for this device in its Bluetooth settings.';
  }

  @override
  List<Contact> get favorites => const []; // phone contacts (PBAP) come later

  _Call? get _primary {
    _Call? pick(bool Function(String s) test) {
      for (final c in _calls.values) {
        if (test(c.state)) return c;
      }
      return null;
    }

    return pick((s) => s == 'incoming' || s == 'waiting') ??
        pick((s) => s == 'dialing' || s == 'alerting') ??
        pick((s) => s == 'active') ??
        pick((s) => s == 'held');
  }

  @override
  CallState get state => switch (_primary?.state) {
    'incoming' || 'waiting' => CallState.incoming,
    'dialing' || 'alerting' => CallState.dialing,
    'active' || 'held' => CallState.active,
    _ => CallState.idle,
  };

  @override
  Contact? get other => _primary?.contact;

  @override
  DateTime? get callStarted => _primary?.activeSince;

  @override
  void dial(Contact c) => unawaited(_dial(c.number));

  Future<void> _dial(String number) async {
    final modem = _modem;
    if (modem == null || number.trim().isEmpty) return;
    try {
      await _call(modem, _vcmIf, 'Dial', [DBusString(number), const DBusString('default')]);
    } on DBusInvalidArgsException {
      await _call(modem, _vcmIf, 'Dial', [DBusString(number)]); // older PipeWire: Dial(s)
    } catch (e) {
      debugPrint('Dial failed: $e');
    }
  }

  @override
  void answer() {
    final c = _primary;
    if (c == null) return;
    if (c.state == 'waiting' && _modem != null) {
      // A second call while one is active: hold the first and answer this one.
      unawaited(_safe(() => _call(_modem!, _vcmIf, 'HoldAndAnswer')));
    } else if (c.state == 'incoming') {
      unawaited(_safe(() => _call(c.path, _callIf, 'Answer')));
    }
  }

  @override
  void hangUp() {
    final c = _primary;
    if (c == null) return;
    unawaited(_safe(() => _call(c.path, _callIf, 'Hangup')));
  }

  @override
  void toggleMute() {
    muted = !muted;
    notifyListeners();
    unawaited(_safe(() => _setMicMute(muted)));
  }

  @override
  void setShowCallScreen(bool show) {
    showCallScreen = show;
    notifyListeners();
  }

  @override
  void sendDtmf(String digit) {
    final modem = _modem;
    if (modem == null || state != CallState.active) return;
    unawaited(_safe(() => _call(modem, _vcmIf, 'SendTones', [DBusString(digit)])));
  }

  @override
  void simulateIncoming() {} // real phone: nothing to simulate

  // ---- connection ----

  Future<void> _connect() async {
    if (_disposed) return;
    for (final ep in _endpoints) {
      DBusClient? bus;
      try {
        bus = ep.connect();
        final modems = await _getModems(bus, ep);
        if (_disposed) {
          await bus.close();
          return;
        }
        _bus = bus;
        _endpoint = ep;
        _listen(bus, ep);
        _modems
          ..clear()
          ..addAll(modems);
        debugPrint('Telephony: using ${ep.label} (${ep.service})');
        await _chooseModem();
        return;
      } catch (_) {
        await bus?.close();
      }
    }
    // Nothing yet (e.g. PipeWire not started, or no telephony service): try again later.
    _retry = Timer(_retryEvery, _connect);
  }

  Future<Map<DBusObjectPath, Map<String, DBusValue>>> _getModems(DBusClient bus, TelephonyEndpoint ep) async {
    final r = await bus.callMethod(
      destination: ep.service,
      path: DBusObjectPath(ep.managerPath),
      interface: _mgrIf,
      name: 'GetModems',
      replySignature: DBusSignature('a(oa{sv})'),
    );
    return _pathDict(r.returnValues[0]);
  }

  static Map<DBusObjectPath, Map<String, DBusValue>> _pathDict(DBusValue v) => {
    for (final e in v.asArray())
      e.asStruct()[0].asObjectPath(): Map.of(e.asStruct()[1].asStringVariantDict()),
  };

  void _listen(DBusClient bus, TelephonyEndpoint ep) {
    _subs.add(DBusSignalStream(bus, sender: ep.service).listen(_onSignal));
    // If the service goes away (PipeWire restarted, oFono stopped), drop everything and reconnect.
    _subs.add(
      bus.nameOwnerChanged.listen((e) {
        if (e.name == ep.service && e.newOwner == null) _reset(reconnect: true);
      }),
    );
  }

  Future<void> _reset({required bool reconnect}) async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final hadCalls = _calls.isNotEmpty;
    _calls.clear();
    _modems.clear();
    _modem = null;
    _endpoint = null;
    if (hadCalls) _callsEnded();
    await _bus?.close();
    _bus = null;
    notifyListeners();
    if (reconnect && !_disposed) _retry = Timer(_retryEvery, _connect);
  }

  /// Use the first modem (phone) with a call manager. Real oFono needs HFP modems powered and
  /// online before the call manager shows up.
  Future<void> _chooseModem() async {
    DBusObjectPath? pick;
    for (final e in _modems.entries) {
      if (_interfaces(e.value).contains(_vcmIf)) {
        pick = e.key;
        break;
      }
    }
    if (pick == null) {
      for (final e in _modems.entries) {
        await _powerUp(e.key, e.value);
      }
    }
    if (pick == _modem) {
      notifyListeners();
      return;
    }
    _modem = pick;
    _calls.clear();
    if (pick != null) {
      try {
        final r = await _bus!.callMethod(
          destination: _endpoint!.service,
          path: pick,
          interface: _vcmIf,
          name: 'GetCalls',
          replySignature: DBusSignature('a(oa{sv})'),
        );
        _pathDict(r.returnValues[0]).forEach(_addCall);
      } catch (e) {
        debugPrint('GetCalls failed: $e');
      }
    }
    notifyListeners();
  }

  Future<void> _powerUp(DBusObjectPath path, Map<String, DBusValue> props) async {
    if (props['Type']?.asString() != 'hfp') return;
    for (final p in ['Powered', 'Online']) {
      if (props[p]?.asBoolean() == true) continue;
      await _safe(
        () => _call(path, _modemIf, 'SetProperty', [DBusString(p), const DBusVariant(DBusBoolean(true))]),
      );
    }
  }

  static List<String> _interfaces(Map<String, DBusValue> props) =>
      props['Interfaces'] == null ? const [] : props['Interfaces']!.asStringArray().toList();

  void _onSignal(DBusSignal s) {
    final iface = s.interface;
    final name = s.name;
    if (iface == _mgrIf && name == 'ModemAdded') {
      _modems[s.values[0].asObjectPath()] = Map.of(s.values[1].asStringVariantDict());
      unawaited(_chooseModem());
    } else if (iface == _mgrIf && name == 'ModemRemoved') {
      final path = s.values[0].asObjectPath();
      _modems.remove(path);
      if (path == _modem) {
        final hadCalls = _calls.isNotEmpty;
        _calls.clear();
        _modem = null;
        if (hadCalls) _callsEnded();
      }
      unawaited(_chooseModem());
    } else if (iface == _modemIf && name == 'PropertyChanged') {
      final props = _modems[s.path];
      if (props == null) return;
      props[s.values[0].asString()] = s.values[1].asVariant();
      unawaited(_chooseModem());
    } else if (iface == _vcmIf && name == 'CallAdded' && s.path == _modem) {
      _addCall(s.values[0].asObjectPath(), Map.of(s.values[1].asStringVariantDict()));
      notifyListeners();
    } else if (iface == _vcmIf && name == 'CallRemoved' && s.path == _modem) {
      _removeCall(s.values[0].asObjectPath());
      notifyListeners();
    } else if (iface == _callIf && name == 'PropertyChanged') {
      final c = _calls[s.path];
      if (c == null) return;
      c.update(s.values[0].asString(), s.values[1].asVariant());
      notifyListeners();
    }
  }

  void _addCall(DBusObjectPath path, Map<String, DBusValue> props) {
    final c = _Call(path, props);
    _calls[path] = c;
    showCallScreen = true; // every new call brings the call screen up
  }

  void _removeCall(DBusObjectPath path) {
    final c = _calls.remove(path);
    if (c == null) return;
    final dir = c.incoming
        ? (c.activeSince != null ? CallDirection.incoming : CallDirection.missed)
        : CallDirection.outgoing;
    recents.insert(0, RecentCall(c.contact, DateTime.now(), dir));
    if (recents.length > 50) recents.removeLast();
    if (_calls.isEmpty) _callsEnded();
  }

  void _callsEnded() {
    showCallScreen = false;
    if (muted) {
      muted = false;
      unawaited(_safe(() => _setMicMute(false)));
    }
  }

  Future<DBusMethodSuccessResponse> _call(
    DBusObjectPath path,
    String iface,
    String method, [
    List<DBusValue> args = const [],
  ]) {
    final bus = _bus;
    if (bus == null || _endpoint == null) throw StateError('No telephony service');
    return bus.callMethod(
      destination: _endpoint!.service,
      path: path,
      interface: iface,
      name: method,
      values: args,
    );
  }

  static Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('Telephony: $e');
    }
  }

  /// Mutes the microphone in PipeWire (works on Raspberry Pi OS and AGL).
  static Future<void> _wpctlMute(bool muted) async {
    await Process.run('wpctl', ['set-mute', '@DEFAULT_AUDIO_SOURCE@', muted ? '1' : '0']);
  }

  // Calls finish asynchronously (D-Bus replies, reconnects); ignore updates after dispose.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _handsFreeCheck.cancel();
    _devices?.removeListener(notifyListeners);
    _devices?.dispose();
    unawaited(_reset(reconnect: false));
    super.dispose();
  }
}

class _Call {
  _Call(this.path, Map<String, DBusValue> props) {
    props.forEach(update);
    incoming = state == 'incoming' || state == 'waiting';
  }

  final DBusObjectPath path;
  String state = 'disconnected';
  String number = '';
  String name = '';
  late final bool incoming;
  DateTime? activeSince;

  Contact get contact => Contact(name.isNotEmpty ? name : (number.isNotEmpty ? number : 'Unknown'), number);

  void update(String key, DBusValue v) {
    if (v is DBusVariant) v = v.value;
    switch (key) {
      case 'State':
        state = v.asString();
        if (state == 'active') activeSince ??= DateTime.now();
      case 'LineIdentification':
        number = v.asString();
      case 'Name':
        name = v.asString();
    }
  }
}
