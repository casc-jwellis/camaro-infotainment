// Platform helpers that need dart:io on Linux and do nothing on web.
export 'platform_stub.dart' if (dart.library.io) 'platform_io.dart';
