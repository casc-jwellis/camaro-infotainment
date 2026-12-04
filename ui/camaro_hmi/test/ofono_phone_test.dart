import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/bluez_devices.dart';
import 'package:camaro_hmi/services/ofono_phone.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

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

  TelephonyEndpoint endpoint(String service, String path) =>
      TelephonyEndpoint('test', () => DBusClient(DBusAddress(address)), service, path);

  test('PipeWire: incoming, answer, mute, tones, hang up, missed, dial out, restart', () async {
    final fake = await _FakeTelephony.start(address, 'org.pipewire.Telephony', '/org/pipewire/Telephony');
    final mutes = <bool>[];
    final phone = OfonoPhoneService(
      endpoints: [endpoint('org.pipewire.Telephony', '/org/pipewire/Telephony')],
      setMicMute: (m) async => mutes.add(m),
      retryEvery: const Duration(milliseconds: 100),
    );
    await until(() => phone.connected, 'connects');
    expect(phone.state, CallState.idle);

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

    // PipeWire restarts: phone drops, then comes back.
    await fake.bus.releaseName('org.pipewire.Telephony');
    await until(() => !phone.connected, 'drops');
    await fake.bus.requestName('org.pipewire.Telephony');
    await until(() => phone.connected, 'reconnects');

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
    expect(phone.connected, isFalse);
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
    expect(fake.ag.setProps, containsAll(['Powered', 'Online']));
    await fake.ag.addCall('incoming', '5550104411', name: 'Mom');
    await until(() => phone.state == CallState.incoming);
    expect(phone.other!.name, 'Mom');
    phone.dispose();
    await fake.close();
  }, skip: skip);
}

// ---------- fakes ----------

class _FakeTelephony {
  _FakeTelephony(this.bus, this.manager, this.ag);

  final DBusClient bus;
  final _Manager manager;
  final _Ag ag;

  static Future<_FakeTelephony> start(
    String address,
    String service,
    String root, {
    bool ofono = false,
  }) async {
    final bus = DBusClient(DBusAddress(address));
    final agPath = root == '/' ? '/hfp/dev_AA' : '$root/ag0';
    final ag = _Ag(bus, DBusObjectPath(agPath), ofono: ofono);
    final manager = _Manager(DBusObjectPath(root), ag);
    await bus.registerObject(manager);
    await bus.registerObject(ag);
    await bus.requestName(service);
    return _FakeTelephony(bus, manager, ag);
  }

  Future<void> addModem() async {
    ag.present = true;
    await manager.emitSignal('org.ofono.Manager', 'ModemAdded', [ag.path, DBusDict.stringVariant(ag.props)]);
  }

  Future<void> close() => bus.close();
}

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
      'Connected': const DBusBoolean(true),
      'UUIDs': DBusArray.string([
        '0000110a-0000-1000-8000-00805f9b34fb',
        '0000111f-0000-1000-8000-00805f9b34fb',
      ]),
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
      return DBusMethodSuccessResponse([
        DBusArray(DBusSignature('(oa{sv})'), [
          if (ag.present) DBusStruct([ag.path, DBusDict.stringVariant(ag.props)]),
        ]),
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
  final calls = <_CallObj>[];
  final setProps = <String>[];
  String tones = '';
  String dialed = '';
  int _n = 0;

  List<String> get _ifaces => online ? ['org.ofono.VoiceCallManager'] : [];

  Map<String, DBusValue> get props => {
    'Interfaces': DBusArray.string(_ifaces),
    if (ofono) ...{
      'Type': const DBusString('hfp'),
      'Powered': DBusBoolean(powered),
      'Online': DBusBoolean(online),
    },
  };

  Future<_CallObj> addCall(String state, String number, {String name = ''}) async {
    final c = _CallObj(this, DBusObjectPath('${path.value}/call${_n++}'), state, number, name);
    calls.add(c);
    await bus.registerObject(c);
    await emitSignal('org.ofono.VoiceCallManager', 'CallAdded', [c.path, DBusDict.stringVariant(c.props)]);
    return c;
  }

  Future<void> removeCall(_CallObj c) async {
    calls.remove(c);
    await emitSignal('org.ofono.VoiceCallManager', 'CallRemoved', [c.path]);
    await bus.unregisterObject(c);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    final vcm = call.interface == 'org.ofono.VoiceCallManager';
    if (vcm && call.name == 'GetCalls') {
      return DBusMethodSuccessResponse([
        DBusArray(DBusSignature('(oa{sv})'), [
          for (final c in calls) DBusStruct([c.path, DBusDict.stringVariant(c.props)]),
        ]),
      ]);
    }
    if (vcm && call.name == 'Dial') {
      dialed = call.values[0].asString();
      final c = await addCall('dialing', dialed);
      return DBusMethodSuccessResponse([c.path]);
    }
    if (vcm && call.name == 'SendTones') {
      tones += call.values[0].asString();
      return DBusMethodSuccessResponse();
    }
    if (call.interface == 'org.ofono.Modem' && call.name == 'SetProperty') {
      final name = call.values[0].asString();
      final value = call.values[1].asVariant().asBoolean();
      setProps.add(name);
      if (name == 'Powered') powered = value;
      if (name == 'Online') online = value;
      unawaited(() async {
        await emitSignal('org.ofono.Modem', 'PropertyChanged', [
          DBusString(name),
          DBusVariant(DBusBoolean(value)),
        ]);
        await emitSignal('org.ofono.Modem', 'PropertyChanged', [
          const DBusString('Interfaces'),
          DBusVariant(DBusArray.string(_ifaces)),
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

  Map<String, DBusValue> get props => {
    'State': DBusString(state),
    'LineIdentification': DBusString(number),
    'Name': DBusString(name),
  };

  Future<void> setState(String s) async {
    state = s;
    await emitSignal('org.ofono.VoiceCall', 'PropertyChanged', [
      const DBusString('State'),
      DBusVariant(DBusString(s)),
    ]);
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != 'org.ofono.VoiceCall') return DBusMethodErrorResponse.unknownInterface();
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
