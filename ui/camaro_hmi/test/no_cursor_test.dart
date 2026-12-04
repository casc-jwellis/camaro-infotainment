import 'dart:ui' as ui;

import 'package:camaro_hmi/platform/no_cursor_binding.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Recorder implements BinaryMessenger {
  final sent = <(String, ByteData?)>[];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    sent.add((channel, message));
    return null;
  }

  @override
  Future<void> handlePlatformMessage(String c, ByteData? d, ui.PlatformMessageResponseCallback? cb) async {}

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}
}

void main() {
  const codec = StandardMethodCodec();

  test('cursor requests become "none", other messages pass through untouched', () {
    final inner = _Recorder();
    final m = NoCursorMessenger(inner);

    m.send(
      'flutter/mousecursor',
      codec.encodeMethodCall(const MethodCall('activateSystemCursor', {'device': 1, 'kind': 'click'})),
    );
    final rewritten = codec.decodeMethodCall(inner.sent.single.$2!);
    expect(rewritten.method, 'activateSystemCursor');
    expect((rewritten.arguments as Map)['kind'], 'none');
    expect((rewritten.arguments as Map)['device'], 1);

    final other = codec.encodeMethodCall(const MethodCall('SystemSound.play', 'click'));
    m.send('flutter/platform', other);
    expect(identical(inner.sent.last.$2, other), isTrue);
  });
}
