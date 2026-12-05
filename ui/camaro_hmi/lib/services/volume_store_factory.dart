// Volumes kept in a file where dart:io exists (Linux), in memory elsewhere (web).
export 'volume_store_stub.dart' if (dart.library.io) 'volume_store_io.dart';
