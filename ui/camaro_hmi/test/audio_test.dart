import 'dart:io';

import 'package:camaro_hmi/services/app_state.dart';
import 'package:camaro_hmi/services/audio.dart';
import 'package:camaro_hmi/services/pw_eq.dart';
import 'package:camaro_hmi/services/volume_memory.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeEq implements EqOutput {
  final applied = <String>[];
  final mutes = <bool>[];
  int failures = 0;
  @override
  Future<void> setMute(bool muted) async => mutes.add(muted);
  @override
  Future<void> apply(List<double> gains, double left, double right) async {
    if (failures > 0) {
      failures--;
      throw Exception('not running yet');
    }
    applied.add('${gains.join(',')} ${left.toStringAsFixed(3)} ${right.toStringAsFixed(3)}');
  }
}

void main() {
  testWidgets('applies the saved EQ preset and balance, and saves changes', (tester) async {
    final app = AppState();
    final eq = FakeEq()..failures = 1; // PipeWire not up yet at start-up
    final store = MemoryVolumeStore({'eq': 2, 'balance': -0.5});
    final audio = AudioSettings(app: app, output: eq, store: store);
    await tester.pump();
    expect(app.eqPreset, 2);
    expect(app.balance, -0.5);
    expect(eq.applied, isEmpty);
    await tester.pump(const Duration(seconds: 6)); // tried again
    // Rock: up to +4 dB, so 2 dB of headroom (0.794); right channel at half for balance.
    expect(eq.applied, ['4.0,1.0,-1.0,2.0,4.0 0.794 0.397']);

    app.update((s) => s.eqPreset = 0);
    await tester.pump();
    expect(eq.applied.last, '0.0,0.0,0.0,0.0,0.0 1.000 0.500');
    await tester.pump(const Duration(seconds: 2));
    expect(store.volumes, {
      'eq': 0,
      'balance': -0.5,
      'fade': 0,
      'brightness': 1,
      'knobBrightness': 0.8,
      'knobClick': 1,
    });

    // Music mute goes to the speakers; it's unmuted at start-up and never saved.
    expect(eq.mutes, [false]);
    app.update((s) => s.musicMuted = true);
    expect(eq.mutes, [false, true]);
    app.update((s) => s.brightness = 0.4);
    await tester.pump(const Duration(seconds: 2));
    expect(store.volumes['brightness'], 0.4);
    expect(store.volumes.containsKey('musicMuted'), isFalse);
    audio.dispose();
  });

  test('PipeWire EQ: finds the camaro_eq node and sets its controls', () async {
    final calls = <List<String>>[];
    final eq = PwEq(
      run: (exe, args) async {
        calls.add([exe, ...args]);
        if (exe == 'pw-dump') {
          return ProcessResult(0, 0, '''[
            {"id": 30, "type": "PipeWire:Interface:Node", "info": {"props": {"node.name": "alsa_output.usb"}}},
            {"id": 41, "type": "PipeWire:Interface:Node", "info": {"props": {"node.name": "camaro_eq"}}}
          ]''', '');
        }
        return ProcessResult(0, 0, '', '');
      },
    );
    await eq.apply([6, 3, 0, 0, 0], 0.5, 1);
    await eq.apply([0, 0, 0, 0, 0], 1, 1);
    expect(calls.where((c) => c[0] == 'pw-dump'), hasLength(1), reason: 'node looked up once');
    expect(calls[1], [
      'pw-cli',
      'set-param',
      '41',
      'Props',
      '{ params = [ "l1:Gain" 6.0 "r1:Gain" 6.0 "l2:Gain" 3.0 "r2:Gain" 3.0 "l3:Gain" 0.0 "r3:Gain" 0.0 '
          '"l4:Gain" 0.0 "r4:Gain" 0.0 "l5:Gain" 0.0 "r5:Gain" 0.0 "lg:Mult" 0.5000 "rg:Mult" 1.0000 ] }',
    ]);
  });

  test('balance labels', () {
    expect(balanceLabel(0), 'Center');
    expect(balanceLabel(-0.15), '15% L');
    expect(balanceLabel(0.3), '30% R');
  });
}
