// Real USB camera where dart:io exists (Linux), none elsewhere (web).
export 'camera_factory_stub.dart' if (dart.library.io) 'camera_factory_io.dart';
