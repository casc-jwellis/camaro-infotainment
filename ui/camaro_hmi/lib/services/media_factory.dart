// Picks the real (Linux/BlueZ) media service where dart:io exists, the mock elsewhere (web).
export 'media_factory_stub.dart' if (dart.library.io) 'media_factory_io.dart';
