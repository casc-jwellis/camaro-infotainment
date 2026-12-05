import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/bluez_devices.dart';
import 'package:camaro_hmi/services/ofono_phone.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:camaro_hmi/services/pw_call_volume.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pw_call_volume_test.dart' show FakePw;

/// Runs OfonoPhoneService against fake telephony services on a private D-Bus daemon:
/// PipeWire's (Raspberry Pi OS) and oFono's (AGL). Skipped where dbus-daemon isn't installed.
void main() {
  final hasDaemon = Process.runSync('which', ['dbus-daemon']).exitCode == 0;
  final skip = hasDaemon ? false : 'dbus-daemon not installed';

  late Process daemon;
  late String address;

  setUp(() async {
    daemon = await Process.start('dbus-daemon', ['--session', '--nofork', '--print-address']);
    address = (await daemon.stdout.transform(utf8.decoder).transform(const LineSplitter()).first).trim();
  });
  tearDown(() => daemon.kill());

  Future<void> until(bool Function() cond, [String? what]) async {
    for (var i = 0; i < 150 && !cond(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(cond(), isTrue, reason: what);
  }

  TelephonyEndpoint endpoint(String service, String path) => TelephonyEndpoint(
    'test',
    () => DBusClient(DBusAddress(address)),
    service,
    path,
    native: service == 'org.pipewire.Telephony',
  );

  test('PipeWire (native API): incoming, answer, mute, tones, hang up, missed, dial out, restart', () async {
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    final mutes = <bool>[];
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      setMicMute: (m) async => mutes.add(m),
      retryEvery: const Duration(milliseconds: 100),
    );
    await until(() => phone.connected, 'connects');
    expect(phone.state, CallState.idle);
    expect(fake.ag.getModemsCalled, isFalse, reason: 'PipeWire is discovered with its own API');

    // Call volume: HFP gain 0..15.
    expect(phone.callVolume, closeTo(9 / 15, 1e-9));
    phone.setCallVolume(12 / 15);
    await until(() => fake.ag.speakerSets.contains(12), 'sets SpeakerVolume');
    await fake.ag.phoneSetsSpeaker(4);
    await until(() => phone.callVolume == 4 / 15, 'follows the phone');

    // Incoming call, answered.
    await fake.ag.addCall('incoming', '+15550101967', name: 'Garage');
    await until(() => phone.state == CallState.incoming, 'rings');
    expect(phone.showCallScreen, isTrue);
    expect(phone.other!.name, 'Garage');
    phone.answer();
    await until(() => phone.state == CallState.active, 'answered');
    expect(phone.callStarted, isNotNull);

    phone.sendDtmf('5');
    await until(() => fake.ag.tones == '5', 'tones');
    phone.toggleMute();
    expect(phone.muted, isTrue);

    phone.hangUp();
    await until(() => phone.state == CallState.idle, 'hung up');
    expect(phone.recents.first.direction, CallDirection.incoming);
    expect(phone.recents.first.contact.name, 'Garage');
    expect(phone.muted, isFalse, reason: 'mute is reset after the call');
    expect(mutes, [true, false]);
    expect(phone.showCallScreen, isFalse);

    // Missed call: rings, caller gives up, no name: shows the number.
    final missed = await fake.ag.addCall('incoming', '5550102244');
    await until(() => phone.state == CallState.incoming);
    await fake.ag.removeCall(missed);
    await until(() => phone.state == CallState.idle);
    expect(phone.recents.first.direction, CallDirection.missed);
    expect(phone.recents.first.contact.name, '5550102244');

    // Dial out: dialing -> alerting -> active.
    phone.dial(const Contact('5550106260', '5550106260'));
    await until(() => fake.ag.dialed == '5550106260', 'dialed');
    await until(() => phone.state == CallState.dialing);
    await fake.ag.calls.last.setState('alerting');
    await fake.ag.calls.last.setState('active');
    await until(() => phone.state == CallState.active);
    phone.hangUp();
    await until(() => phone.state == CallState.idle);
    expect(phone.recents.first.direction, CallDirection.outgoing);

    // Call waiting: hold the active call and answer the new one.
    await fake.ag.addCall('active', '5550101967', name: 'Home');
    await until(() => phone.state == CallState.active);
    await fake.ag.addCall('waiting', '5550104411', name: 'Mom');
    await until(() => phone.state == CallState.incoming);
    expect(phone.other!.name, 'Mom');
    phone.answer();
    await until(() => fake.ag.holdAndAnswer == 1, 'hold and answer');
    for (final c in [...fake.ag.calls]) {
      await fake.ag.removeCall(c);
    }
    await until(() => phone.state == CallState.idle);

    // PipeWire restarts: phone drops, then comes back.
    await fake.bus.releaseName('org.pipewire.Telephony');
    await until(() => !phone.connected, 'drops');
    await fake.bus.requestName('org.pipewire.Telephony');
    await until(() => phone.connected, 'reconnects');

    phone.dispose();
    await fake.close();
  }, skip: skip);

  test('PipeWire: picks up a call already in progress', () async {
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    await fake.ag.addCall('active', '5550100350', name: 'Garage');
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      setMicMute: (_) async {},
      retryEvery: const Duration(milliseconds: 100),
    );
    await until(() => phone.state == CallState.active, 'sees the call');
    expect(phone.other!.name, 'Garage');
    phone.hangUp();
    await until(() => phone.state == CallState.idle, 'hung up');
    phone.dispose();
    await fake.close();
  }, skip: skip);

  test('Older PipeWire without SpeakerVolume: the knob sets the call audio volume instead', () async {
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    fake.ag.hasSpeaker = false;
    final pw = FakePw();
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      callAudioVolume: PwCallVolume(run: pw.run),
      setMicMute: (_) async {},
      retryEvery: const Duration(milliseconds: 100),
    );
    await until(() => phone.connected, 'connects');
    expect(phone.callVolume, isNull, reason: 'no call, no call volume');
    await fake.ag.addCall('active', '5550101967', name: 'Home');
    await until(() => phone.callVolume == 0.40, 'reads the call audio volume');
    phone.stepCallVolume(3);
    await until(() => pw.sets.isNotEmpty, 'sets it');
    expect(pw.sets.single, '42=${(0.40 + 3 / 15).toStringAsFixed(3)}');
    expect(phone.callVolume, closeTo(0.6, 1e-9));
    phone.hangUp();
    await until(() => phone.state == CallState.idle);
    expect(phone.callVolume, isNull);
    phone.dispose();
    await fake.close();
  }, skip: skip);

  test('Starts before the telephony service and finds it later', () async {
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      setMicMute: (_) async {},
      retryEvery: const Duration(milliseconds: 100),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(phone.connected, isFalse);
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    await until(() => phone.connected, 'finds it');
    phone.dispose();
    await fake.close();
  }, skip: skip);

  test('Phone connected for music only: asks it for the hands-free link', () async {
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    fake.ag.present = false; // phone connected, but no calling link yet
    final bluez = await _FakeBluez.start(address, onConnectProfile: () => fake.addModem());
    final devices = BluezDevices(client: DBusClient(DBusAddress(address)));
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      devices: devices,
      setMicMute: (_) async {},
      retryEvery: const Duration(milliseconds: 100),
      handsFreeCheckEvery: const Duration(milliseconds: 200),
    );
    await until(() => devices.phoneName == 'jwePixel', 'sees the phone');
    await until(() => phone.backend != null, 'finds PipeWire');
    expect(phone.connected, isFalse);
    expect(phone.linked, isTrue, reason: 'status bar still shows the phone');
    expect(phone.unavailableReason, contains('jwePixel is connected, but not for calls'));
    await until(() => bluez.connectProfileCalls.isNotEmpty, 'asks for hands-free');
    expect(bluez.connectProfileCalls.first, '0000111f-0000-1000-8000-00805f9b34fb');
    await until(() => phone.connected, 'calling available');
    expect(phone.deviceName, 'jwePixel');
    expect(phone.battery, 0.8);
    phone.dispose();
    await fake.close();
    await bluez.close();
  }, skip: skip);

  test('oFono: powers up the HFP modem, then uses its call manager', () async {
    final fake = await _FakeTelephony.start(address, 'org.ofono', '/', ofono: true);
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony'), endpoint('org.ofono', '/')],
      setMicMute: (_) async {},
      retryEvery: const Duration(milliseconds: 100),
    );
    await until(() => phone.connected, 'modem online');
    expect(fake.ag.getModemsCalled, isTrue);
    expect(fake.ag.setProps, containsAll(['Powered', 'Online']));
    // Call volume: oFono CallVolume 0..100.
    await until(() => phone.callVolume != null, 'reads CallVolume');
    expect(phone.callVolume, closeTo(0.09, 1e-9));
    phone.setCallVolume(0.5);
    await until(() => fake.ag.speakerSets.contains(50), 'sets CallVolume');
    await fake.ag.phoneSetsSpeaker(30);
    await until(() => phone.callVolume == 0.3, 'follows the phone');
    await fake.ag.addCall('incoming', '5550104411', name: 'Mom');
    await until(() => phone.state == CallState.incoming);
    expect(phone.other!.name, 'Mom');
    phone.dispose();
    await fake.close();
  }, skip: skip);
}

// ---------- fakes ----------

const _pwAg = 'org.pipewire.Telephony.AudioGateway1';
const _pwCall = 'org.pipewire.Telephony.Call1';
const _om = 'org.freedesktop.DBus.ObjectManager';

/// PipeWire's telephony service (native API) or oFono (ofono: true).
class _FakeTelephony {
  _FakeTelephony(this.bus, this.manager, this.ag);

  final DBusClient bus;
  final _Manager manager;
  final _Ag ag;

  static Future<_FakeTelephony> start(String address, String service, String root, {bool ofono = false}) async {
    final bus = DBusClient(DBusAddress(address));
    final agPath = root == '/' ? '/hfp/dev_AA' : '$root/ag1';
    final ag = _Ag(bus, DBusObjectPath(agPath), ofono: ofono);
    final manager = _Manager(DBusObjectPath(root), ag);
    await bus.registerObject(manager);
    await bus.registerObject(ag);
    await bus.requestName(service);
    return _FakeTelephony(bus, manager, ag);
  }

  Future<void> addModem() async {
    ag.present = true;
    if (ag.ofono) {
      await manager.emitSignal('org.ofono.Manager', 'ModemAdded', [ag.path, DBusDict.stringVariant(ag.props)]);
    } else {
      await manager.emitSignal(_om, 'InterfacesAdded', [
        ag.path,
        _ifaces({_pwAg: ag.props}),
      ]);
    }
  }

  Future<void> close() => bus.close();
}

DBusDict _ifaces(Map<String, Map<String, DBusValue>> m) => DBusDict(DBusSignature('s'), DBusSignature('a{sv}'), {
  for (final e in m.entries) DBusString(e.key): DBusDict.stringVariant(e.value),
});

DBusDict _objects(Map<DBusObjectPath, Map<String, Map<String, DBusValue>>> m) =>
    DBusDict(DBusSignature('o'), DBusSignature('a{sa{sv}}'), {for (final e in m.entries) e.key: _ifaces(e.value)});

class _FakeBluez {
  _FakeBluez(this.bus, this.device);
  final DBusClient bus;
  final _BluezDevice device;
  List<String> get connectProfileCalls => device.connectProfileCalls;

  static Future<_FakeBluez> start(String address, {required Future<void> Function() onConnectProfile}) async {
    final bus = DBusClient(DBusAddress(address));
    await bus.registerObject(DBusObject(DBusObjectPath('/'), isObjectManager: true));
    final device = _BluezDevice(onConnectProfile);
    await bus.registerObject(device);
    await bus.requestName('org.bluez');
    return _FakeBluez(bus, device);
  }

  Future<void> close() => bus.close();
}

class _BluezDevice extends DBusObject {
  _BluezDevice(this.onConnectProfile) : super(DBusObjectPath('/org/bluez/hci0/dev_04_00_6E_89_73_26'));
  final Future<void> Function() onConnectProfile;
  final connectProfileCalls = <String>[];

  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {
    'org.bluez.Device1': {
      'Alias': const DBusString('jwePixel'),
      'Address': const DBusString('04:00:6E:89:73:26'),
      'Connected': const DBusBoolean(true),
      'UUIDs': DBusArray.string(['0000110a-0000-1000-8000-00805f9b34fb', '0000111f-0000-1000-8000-00805f9b34fb']),
    },
    'org.bluez.Battery1': {'Percentage': const DBusByte(80)},
  };

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == 'org.bluez.Device1' && call.name == 'ConnectProfile') {
      connectProfileCalls.add(call.values[0].asString());
      await onConnectProfile();
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _Manager extends DBusObject {
  _Manager(super.path, this.ag);
  final _Ag ag;

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface == 'org.ofono.Manager' && call.name == 'GetModems') {
      ag.getModemsCalled = true;
      if (!ag.ofono) {
        // What PipeWire on Raspberry Pi OS actually answers: a dict with no properties.
        return DBusMethodSuccessResponse([
          DBusDict(DBusSignature('o'), DBusSignature('a{sv}'), {if (ag.present) ag.path: DBusDict.stringVariant({})}),
        ]);
      }
      return DBusMethodSuccessResponse([
        DBusArray(DBusSignature('(oa{sv})'), [
          if (ag.present) DBusStruct([ag.path, DBusDict.stringVariant(ag.props)]),
        ]),
      ]);
    }
    if (!ag.ofono && call.interface == _om && call.name == 'GetManagedObjects') {
      return DBusMethodSuccessResponse([
        _objects({
          if (ag.present) ag.path: {_pwAg: ag.props},
        }),
      ]);
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _Ag extends DBusObject {
  _Ag(this.bus, super.path, {required this.ofono}) : powered = !ofono, online = !ofono;

  final DBusClient bus;
  final bool ofono; // real oFono: starts powered off, call manager appears once online
  bool present = true; // phone has a hands-free link
  bool powered;
  bool online;
  bool getModemsCalled = false;
  final calls = <_CallObj>[];
  final setProps = <String>[];
  String tones = '';
  String dialed = '';
  int holdAndAnswer = 0;
  int speaker = 9; // HFP gain 0..15 (oFono: 0..100)
  bool hasSpeaker = true; // older PipeWire: no SpeakerVolume
  final speakerSets = <int>[];

  /// The volume changed on the phone itself.
  Future<void> phoneSetsSpeaker(int v) async {
    speaker = v;
    if (ofono) {
      await emitSignal('org.ofono.CallVolume', 'PropertyChanged', [
        const DBusString('SpeakerVolume'),
        DBusVariant(DBusByte(v)),
      ]);
    } else {
      await emitPropertiesChanged(_pwAg, changedProperties: {'SpeakerVolume': DBusByte(v)});
    }
  }

  @override
  Future<DBusMethodResponse> setProperty(String interface, String name, DBusValue value) async {
    if (!ofono && interface == _pwAg && name == 'SpeakerVolume') {
      speaker = (value as DBusByte).value;
      speakerSets.add(speaker);
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.propertyReadOnly();
  }

  int _n = 0;

  List<String> get _ifaceList => online ? ['org.ofono.VoiceCallManager'] : [];

  String get agIface => ofono ? 'org.ofono.VoiceCallManager' : _pwAg;

  Map<String, DBusValue> get props => ofono
      ? {
          'Interfaces': DBusArray.string(_ifaceList),
          'Type': const DBusString('hfp'),
          'Powered': DBusBoolean(powered),
          'Online': DBusBoolean(online),
        }
      : {'Address': const DBusString('04:00:6E:89:73:26'), if (hasSpeaker) 'SpeakerVolume': DBusByte(speaker)};

  Future<_CallObj> addCall(String state, String number, {String name = ''}) async {
    final c = _CallObj(this, DBusObjectPath('${path.value}/call${_n++}'), state, number, name);
    calls.add(c);
    await bus.registerObject(c);
    if (ofono) {
      await emitSignal('org.ofono.VoiceCallManager', 'CallAdded', [c.path, DBusDict.stringVariant(c.props)]);
    } else {
      await emitSignal(_om, 'InterfacesAdded', [
        c.path,
        _ifaces({_pwCall: c.props}),
      ]);
    }
    return c;
  }

  Future<void> removeCall(_CallObj c) async {
    calls.remove(c);
    if (ofono) {
      await emitSignal('org.ofono.VoiceCallManager', 'CallRemoved', [c.path]);
    } else {
      await emitSignal(_om, 'InterfacesRemoved', [
        c.path,
        DBusArray.string([_pwCall]),
      ]);
    }
    await bus.unregisterObject(c);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    final mine = call.interface == agIface;
    if (ofono && mine && call.name == 'GetCalls') {
      return DBusMethodSuccessResponse([
        DBusArray(DBusSignature('(oa{sv})'), [
          for (final c in calls) DBusStruct([c.path, DBusDict.stringVariant(c.props)]),
        ]),
      ]);
    }
    if (!ofono && call.interface == _om && call.name == 'GetManagedObjects') {
      return DBusMethodSuccessResponse([
        _objects({
          for (final c in calls) c.path: {_pwCall: c.props},
        }),
      ]);
    }
    if (mine && call.name == 'Dial') {
      // PipeWire: Dial(s); oFono: Dial(ss).
      if (call.values.length != (ofono ? 2 : 1)) return DBusMethodErrorResponse.invalidArgs();
      dialed = call.values[0].asString();
      final c = await addCall('dialing', dialed);
      return DBusMethodSuccessResponse([c.path]);
    }
    if (mine && call.name == 'SendTones') {
      tones += call.values[0].asString();
      return DBusMethodSuccessResponse();
    }
    if (ofono && call.interface == 'org.ofono.CallVolume' && call.name == 'GetProperties') {
      return DBusMethodSuccessResponse([
        DBusDict.stringVariant({'SpeakerVolume': DBusByte(speaker), 'Muted': const DBusBoolean(false)}),
      ]);
    }
    if (ofono && call.interface == 'org.ofono.CallVolume' && call.name == 'SetProperty') {
      speaker = call.values[1].asVariant().asByte();
      speakerSets.add(speaker);
      return DBusMethodSuccessResponse();
    }
    if (mine && call.name == 'HoldAndAnswer') {
      holdAndAnswer++;
      return DBusMethodSuccessResponse();
    }
    if (ofono && call.interface == 'org.ofono.Modem' && call.name == 'SetProperty') {
      final name = call.values[0].asString();
      final value = call.values[1].asVariant().asBoolean();
      setProps.add(name);
      if (name == 'Powered') powered = value;
      if (name == 'Online') online = value;
      unawaited(() async {
        await emitSignal('org.ofono.Modem', 'PropertyChanged', [DBusString(name), DBusVariant(DBusBoolean(value))]);
        await emitSignal('org.ofono.Modem', 'PropertyChanged', [
          const DBusString('Interfaces'),
          DBusVariant(DBusArray.string(_ifaceList)),
        ]);
      }());
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }
}

class _CallObj extends DBusObject {
  _CallObj(this.ag, super.path, this.state, this.number, this.name);
  final _Ag ag;
  String state;
  final String number;
  final String name;

  String get iface => ag.ofono ? 'org.ofono.VoiceCall' : _pwCall;

  Map<String, DBusValue> get props => {
    'State': DBusString(state),
    'LineIdentification': DBusString(number),
    'Name': DBusString(name),
  };

  Future<void> setState(String s) async {
    state = s;
    if (ag.ofono) {
      await emitSignal('org.ofono.VoiceCall', 'PropertyChanged', [
        const DBusString('State'),
        DBusVariant(DBusString(s)),
      ]);
    } else {
      await emitPropertiesChanged(_pwCall, changedProperties: {'State': DBusString(s)});
    }
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != iface) return DBusMethodErrorResponse.unknownInterface();
    switch (call.name) {
      case 'Answer':
        unawaited(setState('active'));
      case 'Hangup':
        unawaited(() async {
          await setState('disconnected');
          await ag.removeCall(this);
        }());
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }
}
