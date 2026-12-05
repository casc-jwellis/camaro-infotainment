import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';

import 'bluez_devices.dart';
import 'pbap.dart';
import 'pw_call_volume.dart';
import 'phone.dart';

/// Where to find the oFono-style telephony API.
class TelephonyEndpoint {
  const TelephonyEndpoint(this.label, this.connect, this.service, this.managerPath, {this.native = false});

  final String label;
  final DBusClient Function() connect;
  final String service;
  final String managerPath;

  /// PipeWire's own API (ObjectManager + org.pipewire.Telephony.AudioGateway1 / Call1), which
  /// every PipeWire version with telephony has. Otherwise the oFono API.
  final bool native;

  /// Raspberry Pi OS: PipeWire (1.4+) publishes calls on the session bus.
  static final pipewire = TelephonyEndpoint(
    'PipeWire',
    DBusClient.session,
    'org.pipewire.Telephony',
    '/org/pipewire/Telephony',
    native: true,
  );

  /// AGL (and PipeWire with bluez5.telephony.provide-ofono): oFono on the system bus.
  static final ofono = TelephonyEndpoint('oFono', DBusClient.system, 'org.ofono', '/');
}

/// Hands-free calls over D-Bus: PipeWire's telephony API (Raspberry Pi OS) or oFono (AGL).
class OfonoPhoneService extends PhoneService {
  OfonoPhoneService({
    required List<TelephonyEndpoint> endpoints,
    BluezDevices? devices,
    PhoneBook? phoneBook,
    PwCallVolume? callAudioVolume,
    Future<void> Function(bool muted)? setMicMute,
    Duration retryEvery = const Duration(seconds: 5),
    Duration handsFreeCheckEvery = const Duration(seconds: 10),
  }) : _endpoints = endpoints,
       _devices = devices,
       _book = phoneBook,
       _pwVolume = callAudioVolume ?? PwCallVolume(),
       _setMicMute = setMicMute ?? _wpctlMute,
       _retryEvery = retryEvery {
    _devices?.addListener(_devicesChanged);
    _book?.addListener(notifyListeners);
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
  static const _omIf = 'org.freedesktop.DBus.ObjectManager';
  static const _propsIf = 'org.freedesktop.DBus.Properties';
  static const _pwAgIf = 'org.pipewire.Telephony.AudioGateway1';
  static const _pwCallIf = 'org.pipewire.Telephony.Call1';
  static const _callVolIf = 'org.ofono.CallVolume';

  bool get _native => _endpoint?.native ?? false;
  String get _agIface => _native ? _pwAgIf : _vcmIf;
  String get _callIface => _native ? _pwCallIf : _callIf;

  final List<TelephonyEndpoint> _endpoints;
  final BluezDevices? _devices;
  final PhoneBook? _book;
  Timer? _historyRefresh;

  void _devicesChanged() {
    _book?.setPhone(_devices?.phoneAddress);
    notifyListeners();
  }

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
  bool get linked => _modem != null || _devices?.phoneName != null;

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

  /// Calls seen by the app (until the phone's own call history is loaded / refreshed).
  final List<RecentCall> _localRecents = [];

  @override
  List<RecentCall> get recents {
    final history = _book?.history;
    if (history == null) return _localRecents;
    final since = _book!.historyTime!;
    return [..._localRecents.where((r) => r.when.isAfter(since)), ...history];
  }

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
  List<Contact> get favorites => _book?.favorites ?? const [];

  @override
  List<Contact> get contacts => _book?.contacts ?? const [];

  @override
  String? get contactsStatus => _book?.status;

  // Name the caller from the phone's contacts when the call itself has no name.
  Contact _named(Contact c) {
    if (c.name != c.number && c.name != 'Unknown') return c;
    final known = _book?.lookup(c.number);
    return known == null ? c : Contact(known.name, c.number, label: known.label);
  }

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
  Contact? get other => _primary == null ? null : _named(_primary!.contact);

  @override
  DateTime? get callStarted => _primary?.activeSince;

  // ---- call volume: PipeWire AudioGateway1.SpeakerVolume (HFP gain 0..15), oFono CallVolume (0..100)

  int? _speaker;
  int? _speakerPending;
  bool _speakerBusy = false;
  int get _speakerMax => _native ? 15 : 100;

  // Fallback when the telephony service has no speaker volume (older PipeWire): the loudness of
  // the call audio stream itself.
  final PwCallVolume _pwVolume;

  @override
  double? get callVolume {
    if (_modem == null) return null;
    if (_speaker != null) return _speaker! / _speakerMax;
    return _calls.isEmpty ? null : _pwVolume.volume;
  }

  Future<void> _refreshCallAudio() async {
    if (_speaker != null || _calls.isEmpty) return;
    await _pwVolume.refresh(phoneAddress: _devices?.phoneAddress);
    notifyListeners();
  }

  @override
  void stepCallVolume(int clicks) {
    if (_modem == null || _calls.isEmpty) return;
    if (_speaker != null) return super.stepCallVolume(clicks);
    unawaited(() async {
      if (_pwVolume.volume == null) await _pwVolume.refresh(phoneAddress: _devices?.phoneAddress);
      final v = _pwVolume.volume;
      if (v == null) {
        debugPrint('Call volume: no call audio found');
        notifyListeners();
        return;
      }
      await _pwVolume.set((v + clicks / 15).clamp(0.0, 1.0), phoneAddress: _devices?.phoneAddress);
      notifyListeners();
    }());
  }

  @override
  void setCallVolume(double v) {
    final modem = _modem;
    if (modem == null) return;
    if (_speaker == null) {
      if (_calls.isEmpty) return;
      unawaited(_pwVolume.set(v, phoneAddress: _devices?.phoneAddress).then((_) => notifyListeners()));
      notifyListeners();
      return;
    }
    final n = (v.clamp(0.0, 1.0) * _speakerMax).round();
    if (n == _speaker) return;
    _speaker = n;
    _speakerPending = n;
    notifyListeners();
    if (!_speakerBusy) unawaited(_sendSpeaker(modem));
  }

  // Knob turns come fast: one request in flight, the latest value wins.
  Future<void> _sendSpeaker(DBusObjectPath modem) async {
    _speakerBusy = true;
    while (_speakerPending != null && _modem == modem) {
      final n = _speakerPending!;
      _speakerPending = null;
      await _safe(
        () => _native
            ? _call(modem, _propsIf, 'Set', [
                const DBusString(_pwAgIf),
                const DBusString('SpeakerVolume'),
                DBusVariant(DBusByte(n)),
              ])
            : _call(modem, _callVolIf, 'SetProperty', [const DBusString('SpeakerVolume'), DBusVariant(DBusByte(n))]),
      );
    }
    _speakerBusy = false;
  }

  static int? _int(DBusValue? v) {
    if (v is DBusVariant) v = v.value;
    return switch (v) {
      DBusByte b => b.value,
      DBusUint16 b => b.value,
      DBusInt16 b => b.value,
      DBusUint32 b => b.value,
      DBusInt32 b => b.value,
      _ => null,
    };
  }

  Future<void> _readSpeaker(DBusObjectPath modem) async {
    if (_native) {
      _speaker = _int(_modems[modem]?['SpeakerVolume']);
      return;
    }
    try {
      final r = await _call(modem, _callVolIf, 'GetProperties');
      _speaker = _int(r.returnValues[0].asStringVariantDict()['SpeakerVolume']);
    } catch (_) {
      _speaker = null; // no CallVolume on this modem
    }
  }

  @override
  void dial(Contact c) => unawaited(_dial(c.number));

  Future<void> _dial(String number) async {
    final modem = _modem;
    if (modem == null || number.trim().isEmpty) return;
    try {
      if (_native) {
        await _call(modem, _pwAgIf, 'Dial', [DBusString(number)]);
      } else {
        await _call(modem, _vcmIf, 'Dial', [DBusString(number), const DBusString('default')]);
      }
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
      unawaited(_safe(() => _call(_modem!, _agIface, 'HoldAndAnswer')));
    } else if (c.state == 'incoming') {
      unawaited(_safe(() => _call(c.path, _callIface, 'Answer')));
    }
  }

  @override
  void hangUp() {
    final c = _primary;
    if (c == null) return;
    unawaited(_safe(() => _call(c.path, _callIface, 'Hangup')));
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
    unawaited(_safe(() => _call(modem, _agIface, 'SendTones', [DBusString(digit)])));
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
    final mgr = DBusObjectPath(ep.managerPath);
    if (ep.native) {
      // Phones (audio gateways) are the manager's ObjectManager children.
      final objs = await _managedObjects(bus, ep.service, mgr);
      return {
        for (final e in objs.entries)
          if (e.value.containsKey(_pwAgIf)) e.key: e.value[_pwAgIf]!,
      };
    }
    final r = await bus.callMethod(destination: ep.service, path: mgr, interface: _mgrIf, name: 'GetModems');
    return _pathDict(r.returnValues[0]);
  }

  static Future<Map<DBusObjectPath, Map<String, Map<String, DBusValue>>>> _managedObjects(
    DBusClient bus,
    String service,
    DBusObjectPath path,
  ) async {
    final r = await bus.callMethod(
      destination: service,
      path: path,
      interface: _omIf,
      name: 'GetManagedObjects',
      replySignature: DBusSignature('a{oa{sa{sv}}}'),
    );
    return {for (final e in r.returnValues[0].asDict().entries) e.key.asObjectPath(): _ifaceDict(e.value)};
  }

  static Map<String, Map<String, DBusValue>> _ifaceDict(DBusValue v) => {
    for (final e in v.asDict().entries) e.key.asString(): Map.of(e.value.asStringVariantDict()),
  };

  /// oFono's (path, properties) list. Some PipeWire versions send it as a dict instead.
  static Map<DBusObjectPath, Map<String, DBusValue>> _pathDict(DBusValue v) {
    if (v is DBusDict) {
      return {for (final e in v.children.entries) e.key.asObjectPath(): _props(e.value)};
    }
    return {for (final e in v.asArray()) e.asStruct()[0].asObjectPath(): _props(e.asStruct()[1])};
  }

  static Map<String, DBusValue> _props(DBusValue v) =>
      v.signature.value == 'a{sv}' ? Map.of(v.asStringVariantDict()) : <String, DBusValue>{};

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
      if (_native || _interfaces(e.value).contains(_vcmIf)) {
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
    _speaker = null;
    if (pick != null) {
      await _readSpeaker(pick);
      try {
        if (_native) {
          final objs = await _managedObjects(_bus!, _endpoint!.service, pick);
          for (final e in objs.entries) {
            final props = e.value[_pwCallIf];
            if (props != null) _addCall(e.key, props);
          }
        } else {
          final r = await _bus!.callMethod(
            destination: _endpoint!.service,
            path: pick,
            interface: _vcmIf,
            name: 'GetCalls',
          );
          _pathDict(r.returnValues[0]).forEach(_addCall);
        }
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
      await _safe(() => _call(path, _modemIf, 'SetProperty', [DBusString(p), const DBusVariant(DBusBoolean(true))]));
    }
  }

  static List<String> _interfaces(Map<String, DBusValue> props) =>
      props['Interfaces'] == null ? const [] : props['Interfaces']!.asStringArray().toList();

  bool _isCallOf(DBusObjectPath call) => _modem != null && call.value.startsWith('${_modem!.value}/');

  void _onSignal(DBusSignal s) {
    try {
      _handleSignal(s);
    } catch (e) {
      debugPrint('Telephony signal ${s.interface}.${s.name}: $e');
    }
  }

  void _handleSignal(DBusSignal s) {
    final iface = s.interface;
    final name = s.name;
    if (iface == _omIf && name == 'InterfacesAdded') {
      final path = s.values[0].asObjectPath();
      final ifaces = _ifaceDict(s.values[1]);
      if (_native && ifaces.containsKey(_pwAgIf)) {
        _modems[path] = ifaces[_pwAgIf]!;
        unawaited(_chooseModem());
      }
      if (_native && ifaces.containsKey(_pwCallIf) && _isCallOf(path)) {
        _addCall(path, ifaces[_pwCallIf]!);
        notifyListeners();
      }
    } else if (iface == _omIf && name == 'InterfacesRemoved') {
      final path = s.values[0].asObjectPath();
      final ifaces = s.values[1].asStringArray();
      if (_native && ifaces.contains(_pwAgIf)) _modemGone(path);
      if (_native && ifaces.contains(_pwCallIf)) {
        _removeCall(path);
        notifyListeners();
      }
    } else if (iface == _propsIf && name == 'PropertiesChanged' && s.values[0].asString() == _pwAgIf) {
      final props = _modems[s.path];
      if (props == null) return;
      props.addAll(s.values[1].asStringVariantDict());
      final v = _int(props['SpeakerVolume']);
      if (s.path == _modem && v != null && _speakerPending == null && !_speakerBusy) {
        _speaker = v; // changed on the phone
        notifyListeners();
      }
    } else if (iface == _propsIf && name == 'PropertiesChanged') {
      if (s.values[0].asString() != _pwCallIf) return;
      final c = _calls[s.path];
      if (c == null) return;
      s.values[1].asStringVariantDict().forEach(c.update);
      notifyListeners();
    } else if (iface == _mgrIf && name == 'ModemAdded') {
      final path = s.values[0].asObjectPath();
      if (_native) return; // PipeWire also announces phones as InterfacesAdded
      _modems[path] = _props(s.values[1]);
      unawaited(_chooseModem());
    } else if (iface == _mgrIf && name == 'ModemRemoved') {
      if (!_native) _modemGone(s.values[0].asObjectPath());
    } else if (iface == _modemIf && name == 'PropertyChanged') {
      final props = _modems[s.path];
      if (props == null) return;
      props[s.values[0].asString()] = s.values[1].asVariant();
      unawaited(_chooseModem());
    } else if (iface == _vcmIf && name == 'CallAdded' && s.path == _modem && !_native) {
      _addCall(s.values[0].asObjectPath(), _props(s.values[1]));
      notifyListeners();
    } else if (iface == _vcmIf && name == 'CallRemoved' && s.path == _modem && !_native) {
      _removeCall(s.values[0].asObjectPath());
      notifyListeners();
    } else if (iface == _callVolIf && name == 'PropertyChanged' && s.path == _modem && !_native) {
      if (s.values[0].asString() != 'SpeakerVolume') return;
      final v = _int(s.values[1]);
      if (v != null && _speakerPending == null && !_speakerBusy) {
        _speaker = v;
        notifyListeners();
      }
    } else if (iface == _callIf && name == 'PropertyChanged' && !_native) {
      final c = _calls[s.path];
      if (c == null) return;
      c.update(s.values[0].asString(), s.values[1].asVariant());
      notifyListeners();
    }
  }

  void _modemGone(DBusObjectPath path) {
    _modems.remove(path);
    if (path == _modem) {
      final hadCalls = _calls.isNotEmpty;
      _calls.clear();
      _modem = null;
      if (hadCalls) _callsEnded();
    }
    unawaited(_chooseModem());
  }

  void _addCall(DBusObjectPath path, Map<String, DBusValue> props) {
    final known = _calls[path];
    if (known != null) {
      props.forEach(known.update);
      return;
    }
    _calls[path] = _Call(path, props);
    showCallScreen = true; // every new call brings the call screen up
    // The call audio may connect a moment later (on answer): look for it now and again shortly.
    unawaited(_refreshCallAudio());
    Timer(const Duration(seconds: 2), () => unawaited(_refreshCallAudio()));
  }

  void _removeCall(DBusObjectPath path) {
    final c = _calls.remove(path);
    if (c == null) return;
    final dir = c.incoming
        ? (c.activeSince != null ? CallDirection.incoming : CallDirection.missed)
        : CallDirection.outgoing;
    _localRecents.insert(0, RecentCall(_named(c.contact), DateTime.now(), dir));
    if (_localRecents.length > 50) _localRecents.removeLast();
    if (_calls.isEmpty) _callsEnded();
  }

  void _callsEnded() {
    showCallScreen = false;
    _pwVolume.reset();
    // The phone writes its call log a moment after the call ends.
    _historyRefresh?.cancel();
    _historyRefresh = Timer(const Duration(seconds: 3), () => _book?.refreshHistory());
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
    return bus.callMethod(destination: _endpoint!.service, path: path, interface: iface, name: method, values: args);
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
    _historyRefresh?.cancel();
    _devices?.removeListener(_devicesChanged);
    _devices?.dispose();
    _book?.removeListener(notifyListeners);
    _book?.dispose();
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
