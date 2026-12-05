import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/bluetooth_media.dart';
import 'package:camaro_hmi/services/bluez_player.dart';
import 'package:camaro_hmi/services/media.dart';
import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs BluezPlayer against a fake BlueZ on a private D-Bus daemon: a connected "phone" with an
/// AVRCP player and an A2DP transport. Skipped where dbus-daemon isn't installed.
void main() {
  final hasDaemon = Process.runSync('which', ['dbus-daemon']).exitCode == 0;

  late Process daemon;
  late String address;
  late DBusClient bluezSide;
  late _FakePlayer fakePlayer;
  late _FakeTransport fakeTransport;
  late DBusObject root;

  setUp(() async {
    daemon = await Process.start('dbus-daemon', ['--session', '--nofork', '--print-address']);
    address = (await daemon.stdout.transform(utf8.decoder).transform(const LineSplitter()).first).trim();
    bluezSide = DBusClient(DBusAddress(address));
    root = DBusObject(DBusObjectPath('/'), isObjectManager: true);
    await bluezSide.registerObject(root);
    await bluezSide.registerObject(_FakeDevice());
    fakePlayer = _FakePlayer();
    await bluezSide.registerObject(fakePlayer);
    // An idle call-audio transport next to the active music one.
    await bluezSide.registerObject(_FakeTransport('fd0', 'idle'));
    fakeTransport = _FakeTransport('fd1', 'active');
    await bluezSide.registerObject(fakeTransport);
    await bluezSide.requestName('org.bluez');
  });

  tearDown(() async {
    await bluezSide.close();
    daemon.kill();
  });

  Future<void> until(bool Function() cond) async {
    for (var i = 0; i < 100 && !cond(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(cond(), isTrue);
  }

  test('reads track, controls playback and volume, follows changes', () async {
    final player = BluezPlayer(client: DBusClient(DBusAddress(address)));
    await player.start();

    expect(player.error, isNull);
    expect(player.available, isTrue);
    expect(player.deviceName, 'Pixel 9 Pro');
    expect(player.title, 'Open Road');
    expect(player.artist, 'The Small Blocks');
    expect(player.durationMs, 221000);
    expect(player.playing, isTrue);
    expect(player.volume, 64);

    await player.pause();
    await until(() => player.status == 'paused');
    expect(fakePlayer.calls, ['Pause']);

    await player.next();
    await until(() => player.title == 'Midnight Cruise');
    expect(player.positionMs, 0);

    // 1:30 into the song: "previous" restarts it, and the phone doesn't say so.
    fakePlayer.position = 90000;
    await fakePlayer.emitPropertiesChanged(
      'org.bluez.MediaPlayer1',
      changedProperties: {'Position': const DBusUint32(90000)},
    );
    await until(() => player.positionMs >= 90000);
    await player.previous();
    expect(player.positionMs, lessThan(1000), reason: 'progress bar back to the start');
    expect(player.title, 'Midnight Cruise');
    await player.setVolume(90); // other changes from BlueZ must not bring the old position back
    await until(() => fakeTransport.volume == 90);
    expect(player.positionMs, lessThan(2000));
    // When the phone does report a position, that wins.
    fakePlayer.position = 15000;
    await fakePlayer.emitPropertiesChanged(
      'org.bluez.MediaPlayer1',
      changedProperties: {'Position': const DBusUint32(15000)},
    );
    await until(() => player.positionMs >= 15000);
    fakePlayer.position = 0;

    await player.setVolume(100);
    await until(() => fakeTransport.volume == 100);

    // A slider drag: many quick changes are coalesced and end on the last value.
    fakeTransport.sets = 0;
    for (var v = 0; v <= 60; v += 3) {
      unawaited(player.setVolume(v));
    }
    await until(() => fakeTransport.volume == 60);
    expect(fakeTransport.sets, lessThan(5));

    // Phone stops its player (e.g. music app closed): device still connected.
    await root.emitInterfacesRemoved(fakePlayer.path, ['org.bluez.MediaPlayer1']);
    await until(() => !player.available);
    expect(player.deviceName, 'Pixel 9 Pro');

    final media = BluetoothMediaService(player, MockMediaService());
    expect(media.current, isNull);
    expect(media.statusMessage, contains('Pixel 9 Pro is connected'));
    media.dispose();
  }, skip: hasDaemon ? false : 'dbus-daemon not installed');
}

const _dev = '/org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF';

class _FakeDevice extends DBusObject {
  _FakeDevice() : super(DBusObjectPath(_dev));

  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {
    'org.bluez.Device1': {
      'Name': const DBusString('Pixel 9 Pro'),
      'Alias': const DBusString('Pixel 9 Pro'),
      'Connected': const DBusBoolean(true),
    },
  };
}

class _FakePlayer extends DBusObject {
  _FakePlayer() : super(DBusObjectPath('$_dev/player0'));

  final calls = <String>[];
  String status = 'playing';
  int trackNo = 0;
  int position = 0;
  bool reportRestart = false; // many phones don't report going back to the start of a song
  static const _tracks = [
    ('Open Road', 'The Small Blocks', 'Four on the Floor', 221000),
    ('Midnight Cruise', 'Bolero', 'Night Moves', 252000),
  ];

  Map<String, DBusValue> get _props {
    final (title, artist, album, ms) = _tracks[trackNo % _tracks.length];
    return {
      'Status': DBusString(status),
      'Position': DBusUint32(position),
      'Device': DBusObjectPath(_dev),
      'Track': DBusDict.stringVariant({
        'Title': DBusString(title),
        'Artist': DBusString(artist),
        'Album': DBusString(album),
        'Duration': DBusUint32(ms),
      }),
    };
  }

  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {'org.bluez.MediaPlayer1': _props};

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != 'org.bluez.MediaPlayer1') return DBusMethodErrorResponse.unknownInterface();
    calls.add(call.name);
    switch (call.name) {
      case 'Play':
        status = 'playing';
      case 'Pause':
        status = 'paused';
      case 'Next':
        trackNo++;
      case 'Previous':
        if (position > 3000) {
          if (!reportRestart) return DBusMethodSuccessResponse(); // restarted, nothing reported
          position = 0;
        } else {
          trackNo--;
        }
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    unawaited(emitPropertiesChanged('org.bluez.MediaPlayer1', changedProperties: _props));
    return DBusMethodSuccessResponse();
  }
}

class _FakeTransport extends DBusObject {
  _FakeTransport(String name, this.state) : super(DBusObjectPath('$_dev/$name'));

  final String state;
  int volume = 64;
  int sets = 0;

  @override
  Map<String, Map<String, DBusValue>> get interfacesAndProperties => {
    'org.bluez.MediaTransport1': {
      'Device': DBusObjectPath(_dev),
      'State': DBusString(state),
      'Volume': DBusUint16(volume),
    },
  };

  @override
  Future<DBusMethodResponse> setProperty(String interface, String name, DBusValue value) async {
    if (interface == 'org.bluez.MediaTransport1' && name == 'Volume') {
      if (state != 'active') return DBusMethodErrorResponse.failed('Internal error');
      sets++;
      volume = value.asUint16();
      unawaited(emitPropertiesChanged(interface, changedProperties: {'Volume': DBusUint16(volume)}));
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownProperty();
  }
}
