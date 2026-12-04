// Real hands-free calls where dart:io exists (Linux), mock elsewhere (web).
export 'phone_factory_stub.dart' if (dart.library.io) 'phone_factory_io.dart';
