import 'dart:io';

import 'knob.dart';
import 'serial_knob.dart';

KnobService createKnobService() => Platform.isLinux ? SerialKnob() : NoKnob();
