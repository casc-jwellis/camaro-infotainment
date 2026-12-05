import 'dart:io';

import 'audio.dart';
import 'pw_eq.dart';

EqOutput createEqOutput() => Platform.isLinux && Platform.environment['FLUTTER_TEST'] != 'true' ? PwEq() : NoEqOutput();
