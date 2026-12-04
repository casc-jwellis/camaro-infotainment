import 'dart:io';

import 'bluetooth_media.dart';
import 'bluez_player.dart';
import 'media.dart';

/// Real Bluetooth on Linux (Raspberry Pi OS, AGL). Set CAMARO_MOCK=1 to use fake data everywhere.
MediaService createMediaService() {
  if (Platform.isLinux && Platform.environment['CAMARO_MOCK'] != '1') {
    return BluetoothMediaService(BluezPlayer(), MockMediaService());
  }
  return MockMediaService();
}
