import 'dart:io';

import 'package:camaro_hmi/services/media.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:camaro_hmi/services/volume_memory.dart';
import 'package:camaro_hmi/services/volume_store_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // testWidgets: its clock is fake, so the restore windows can be stepped through.
  testWidgets('puts the music and call volumes back when their mode returns', (tester) async {
    final media = MockMediaService()..volume = 0.9; // the phone came up at a different volume
    final phone = MockPhoneService()..callVolume = 0.2;
    final store = MemoryVolumeStore({'media': 0.3, 'call': 0.8}); // from before the restart
    final mem = VolumeMemory(media: media, phone: phone, store: store);
    await tester.pump();
    expect(media.volume, 0.3, reason: 'remembered music volume after a restart');

    media.setVolume(0.95); // the phone changes it while reconnecting
    expect(media.volume, 0.3, reason: 'put back while settling');

    await tester.pump(const Duration(seconds: 11)); // settled
    mem.userAdjusted();
    media.setVolume(0.5); // the user turns it up
    expect(mem.mediaVolume, 0.5);

    // A call: the call volume comes back, whatever the phone started it at.
    phone.simulateIncoming();
    phone.answer();
    expect(phone.callVolume, closeTo(0.8, 0.04));
    media.setVolume(1.0); // phones often change the music volume around a call
    mem.userAdjusted();
    phone.setCallVolume(0.4); // the user turns the call down
    expect(mem.callVolume, closeTo(0.4, 0.04));

    phone.hangUp();
    expect(media.volume, 0.5, reason: 'music volume back after the call');
    await tester.pump(const Duration(seconds: 11));
    expect(store.volumes['media'], 0.5);
    expect(store.volumes['call'], closeTo(0.4, 0.04));

    // Next call starts at the user's last call volume.
    phone.callVolume = 0.6;
    phone.dial(const Contact('Test', '555'));
    await tester.pump(const Duration(seconds: 4)); // connects
    expect(phone.state, CallState.active);
    expect(phone.callVolume, closeTo(0.4, 0.04));
    phone.hangUp();

    await tester.pump(const Duration(seconds: 11));
    mem.dispose();
    media.dispose();
    phone.dispose();
  });

  test('keeps the volumes in a file', () async {
    final dir = await Directory.systemTemp.createTemp('vol');
    final store = FileVolumeStore(File('${dir.path}/camaro-hmi/volume.json'));
    expect(await store.load(), isEmpty);
    await store.save({'media': 0.5, 'call': 0.4});
    expect(await FileVolumeStore(File('${dir.path}/camaro-hmi/volume.json')).load(), {'media': 0.5, 'call': 0.4});
    await dir.delete(recursive: true);
  });
}
