import 'dart:io';

import 'package:camaro_hmi/app.dart';
import 'package:camaro_hmi/services/camera.dart';
import 'package:camaro_hmi/services/knob.dart';
import 'package:camaro_hmi/services/media.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:camaro_hmi/services/serial_knob.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses the firmware lines', () {
    expect(KnobEvent.parse('turn +1')!.steps, 1);
    expect(KnobEvent.parse('turn -1\r')!.steps, -1);
    expect(KnobEvent.parse('press')!.action, KnobAction.press);
    expect(KnobEvent.parse('hold')!.action, KnobAction.hold);
    expect(KnobEvent.parse('pong camaro-knob 1.1'), isNull);
    expect(KnobEvent.parse('turn x'), isNull);
  });

  testWidgets('turn = volume with a volume bar, press = play/pause / answer / hang up, hold = hang up', (tester) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final knob = FakeKnob();
    final media = MockMediaService();
    final phone = MockPhoneService();
    await tester.pumpWidget(CamaroHmi(media: media, phone: phone, camera: NoCameraService(), knob: knob));
    await tester.pump();
    expect(knob.mode, KnobMode.media, reason: 'knob screen: speaker');
    expect(knob.accent, 0xD0343B, reason: 'volume arc in the accent color');

    final start = media.volume;
    for (var i = 0; i < 3; i++) {
      knob.emit(const KnobEvent(KnobAction.turn, 1));
    }
    await tester.pump(); // deliver the events
    await tester.pump(); // draw the volume bar
    expect(media.volume, closeTo(start + 0.09, 1e-9));
    expect(knob.volume, media.volume, reason: 'knob arc follows the music volume');
    expect(find.text('${(media.volume * 100).round()}'), findsOneWidget, reason: 'volume bar shows');
    knob.emit(const KnobEvent(KnobAction.turn, -100));
    await tester.pump();
    expect(media.volume, 0);
    await tester.pump(const Duration(seconds: 2)); // bar fades

    final playing = media.playing;
    knob.emit(const KnobEvent(KnobAction.press));
    await tester.pump();
    expect(media.playing, !playing);

    phone.simulateIncoming();
    await tester.pump();
    expect(knob.mode, KnobMode.ring, reason: 'knob screen: green phone');
    knob.emit(const KnobEvent(KnobAction.press));
    await tester.pump();
    expect(phone.state, CallState.active, reason: 'press answers');
    expect(knob.mode, KnobMode.call, reason: 'knob screen: red phone');
    expect(media.playing, !playing, reason: 'and does not touch the music');
    // In a call the knob is the call volume, one hands-free level per click.
    final callStart = phone.callVolume!;
    knob.emit(const KnobEvent(KnobAction.turn, 2));
    await tester.pump();
    await tester.pump();
    expect(phone.callVolume, closeTo(callStart + 2 / 15, 1e-9));
    expect(knob.volume, phone.callVolume, reason: 'in a call the arc is the call volume');
    expect(media.volume, 0, reason: 'music volume untouched');
    expect(find.text('Call'), findsOneWidget);
    knob.emit(const KnobEvent(KnobAction.press));
    await tester.pump();
    expect(phone.state, CallState.idle, reason: 'press hangs up');
    expect(knob.mode, KnobMode.media, reason: 'knob screen: speaker again');
    expect(media.playing, !playing, reason: 'hanging up does not touch the music');

    phone.simulateIncoming();
    await tester.pump();
    knob.emit(const KnobEvent(KnobAction.hold));
    await tester.pump();
    expect(phone.state, CallState.idle, reason: 'hold declines');
    expect(knob.mode, KnobMode.media);
    await tester.pump(const Duration(seconds: 2));
  });

  final hasPython = Process.runSync('which', ['python3']).exitCode == 0;

  test(
    'SerialKnob reads the knob\'s lines from a serial port (pseudo-terminal)',
    () async {
      // A pseudo-terminal stands in for the knob (test/fixtures/fake_knob_tty.py): it forwards
      // what we write to its stdin, and answers the app's "ping".
      final helper = await Process.start('python3', ['test/fixtures/fake_knob_tty.py']);
      final lines = helper.stdout.transform(const SystemEncoding().decoder).asBroadcastStream();
      final port = (await lines.first).trim();
      final sent = <String>[];
      lines.listen(
        (l) => sent.addAll(l.split('\n').where((x) => x.startsWith('got ')).map((x) => x.substring(4).trim())),
      );
      final knob = SerialKnob(findPort: () async => port, retryEvery: const Duration(milliseconds: 100));
      final got = <String>[];
      knob.events.listen((e) => got.add('$e'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      helper.stdin.writeln('turn +1');
      helper.stdin.writeln('turn -1');
      helper.stdin.writeln('press');
      helper.stdin.writeln('hold');
      await helper.stdin.flush();
      for (var i = 0; i < 100 && got.length < 4; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(got, ['turn 1', 'turn -1', 'press', 'hold']);
      expect(knob.firmware, 'camaro-knob 1.3');
      expect(sent, ['ping', 'vol -', 'mode media'], reason: 'tells the knob its screen on connect');
      knob.setVolume(0.5);
      knob.setVolume(0.5); // unchanged: not sent again
      knob.setAccent(0x3C82D0);
      knob.setMode(KnobMode.ring);
      knob.setMode(KnobMode.call);
      for (var i = 0; i < 100 && sent.length < 7; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(sent, ['ping', 'vol -', 'mode media', 'vol 50', 'accent 3c82d0', 'mode ring', 'mode call']);
      knob.dispose();
      helper.kill();
    },
    skip: hasPython ? false : 'python3 not installed',
  );
}
