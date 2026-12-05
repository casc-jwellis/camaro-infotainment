import 'dart:convert';
import 'dart:io';

import 'package:camaro_hmi/services/pw_call_volume.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake pw-dump / wpctl: a music (A2DP) source, the call (hands-free) source, a mic.
class FakePw {
  bool callAudio = true;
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
            'media.class': 'Audio/Source',
            'node.name': 'bluez_input.04_00_6E_89_73_26.2',
            'device.api': 'bluez5',
            'api.bluez5.profile': 'a2dp-sink',
            'api.bluez5.address': '04:00:6E:89:73:26',
          }),
          if (callAudio)
            node(42, {
              'media.class': 'Audio/Source',
              'node.name': 'bluez_input.04_00_6E_89_73_26.0',
              'device.api': 'bluez5',
              'api.bluez5.profile': 'headset-head-unit',
              'api.bluez5.address': '04:00:6E:89:73:26',
            }),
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
    expect(pw.sets, ['42=0.600']);
    expect(pw.volumes[57], 0.80, reason: 'music untouched');
  });

  test('no call audio yet: nothing set', () async {
    final pw = FakePw()..callAudio = false;
    final vol = PwCallVolume(run: pw.run);
    await vol.set(0.5);
    expect(vol.volume, isNull);
    expect(pw.sets, isEmpty);
  });
}
