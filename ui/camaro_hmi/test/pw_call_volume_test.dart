import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/pw_call_volume.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake pw-dump / wpctl: a music (A2DP) source, the call (hands-free) source, a mic.
class FakePw {
  bool callAudio = true;
  bool piStyle = true; // Raspberry Pi OS: the call audio is a playback stream
  final volumes = <int, double>{42: 0.40, 57: 0.80};
  final sets = <String>[];

  Future<ProcessResult> run(String exe, List<String> args) async {
    if (exe == 'pw-dump') {
      Map<String, dynamic> node(int id, Map<String, String> props) => {
        'id': id,
        'type': 'PipeWire:Interface:Node',
        'info': {'props': props},
      };
      return ProcessResult(
        1,
        0,
        jsonEncode([
          {'id': 0, 'type': 'PipeWire:Interface:Core'},
          node(57, {
            'media.class': 'Stream/Output/Audio',
            'node.name': 'bluez_input.04_00_6E_89_73_26.2',
            'device.api': 'bluez5',
            'api.bluez5.profile': 'a2dp-source',
            'api.bluez5.address': '04:00:6E:89:73:26',
          }),
          // What Raspberry Pi OS shows during a call (from the Pi's pw-dump): the phone's voice as
          // a playback stream; the Pi's mic going out as bluez_output.
          if (callAudio) ...[
            node(42, {
              'media.class': piStyle ? 'Stream/Output/Audio' : 'Audio/Source',
              'node.name': 'bluez_input.04_00_6E_89_73_26.0',
              'device.api': 'bluez5',
              'api.bluez5.profile': piStyle ? 'headset-audio-gateway' : 'headset-head-unit',
              'api.bluez5.address': '04:00:6E:89:73:26',
            }),
            node(43, {
              'media.class': 'Stream/Input/Audio',
              'node.name': 'bluez_output.04_00_6E_89_73_26.1',
              'device.api': 'bluez5',
              'api.bluez5.profile': 'headset-audio-gateway',
            }),
          ],
          node(44, {'media.class': 'Midi/Bridge', 'node.name': 'bluez_midi.server'}),
          node(60, {'media.class': 'Audio/Source', 'node.name': 'alsa_input.usb-C920'}),
        ]),
        '',
      );
    }
    if (exe == 'wpctl' && args[0] == 'get-volume') {
      final v = volumes[int.parse(args[1])];
      return ProcessResult(1, v == null ? 1 : 0, v == null ? '' : 'Volume: ${v.toStringAsFixed(2)}\n', '');
    }
    if (exe == 'wpctl' && args[0] == 'set-volume') {
      sets.add('${args[1]}=${args[2]}');
      volumes[int.parse(args[1])] = double.parse(args[2]);
      return ProcessResult(1, 0, '', '');
    }
    return ProcessResult(1, 127, '', 'unknown');
  }
}

void main() {
  test('finds the call audio (not the music), reads and sets its volume', () async {
    final pw = FakePw();
    final vol = PwCallVolume(run: pw.run);
    await vol.refresh(phoneAddress: '04:00:6e:89:73:26');
    expect(vol.volume, 0.40);
    await vol.set(0.6);
    expect(pw.sets, ['42=0.600'], reason: 'the voice coming in, not the mic going out or the music');
    expect(pw.volumes[57], 0.80, reason: 'music untouched');
  });

  test('other setups: the call audio as an Audio/Source node', () async {
    final pw = FakePw()..piStyle = false;
    final vol = PwCallVolume(run: pw.run);
    await vol.refresh();
    expect(vol.volume, 0.40);
  });

  test('no call audio yet: nothing set', () async {
    final pw = FakePw()..callAudio = false;
    final vol = PwCallVolume(run: pw.run);
    await vol.set(0.5);
    expect(vol.volume, isNull);
    expect(pw.sets, isEmpty);
  });
}
