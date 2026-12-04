import 'dart:io';

/// Hide the mouse pointer (car/kiosk mode): CAMARO_HIDE_CURSOR=1.
bool get hideCursor => Platform.environment['CAMARO_HIDE_CURSOR'] == '1';

/// Whether the app can quit itself (desktop builds).
bool get canExit => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

/// Exit code 0 tells the Pi launcher this was on purpose (don't restart).
void exitApp() => exit(0);
