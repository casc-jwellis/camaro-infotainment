import 'dart:io';

import 'bluez_devices.dart';
import 'ofono_phone.dart';
import 'pbap.dart';
import 'phone.dart';

/// Real calls on Linux: PipeWire telephony (Raspberry Pi OS) or oFono (AGL), whichever answers.
/// CAMARO_MOCK=1 uses fake data.
PhoneService createPhoneService() {
  if (Platform.isLinux && Platform.environment['CAMARO_MOCK'] != '1') {
    return OfonoPhoneService(
      endpoints: [TelephonyEndpoint.pipewire, TelephonyEndpoint.ofono],
      devices: BluezDevices(),
      phoneBook: PhoneBook(),
    );
  }
  return MockPhoneService();
}
