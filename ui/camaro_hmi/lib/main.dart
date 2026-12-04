import 'package:flutter/material.dart';

import 'app.dart';
import 'platform/no_cursor_binding.dart';
import 'platform/platform.dart' as platform;

void main() {
  if (platform.hideCursor) NoCursorBinding(); // car mode: CAMARO_HIDE_CURSOR=1
  runApp(const CamaroHmi());
}
