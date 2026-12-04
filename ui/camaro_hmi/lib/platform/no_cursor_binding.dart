import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// App binding that hides the mouse pointer everywhere (car mode, touch only).
///
/// Flutter picks the cursor per widget (buttons ask for a hand, etc.), so a single MouseRegion
/// can't hide it. Instead this rewrites every cursor request sent to the engine to "none".
class NoCursorBinding extends WidgetsFlutterBinding {
  @override
  BinaryMessenger createBinaryMessenger() => NoCursorMessenger(super.createBinaryMessenger());
}

/// Rewrites mouse-cursor requests to "none"; everything else passes through.
class NoCursorMessenger implements BinaryMessenger {
  NoCursorMessenger(this._inner);

  final BinaryMessenger _inner;
  static const _codec = StandardMethodCodec();

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel == SystemChannels.mouseCursor.name && message != null) {
      final call = _codec.decodeMethodCall(message);
      if (call.method == 'activateSystemCursor' && call.arguments is Map) {
        final args = Map<Object?, Object?>.of(call.arguments as Map)..['kind'] = 'none';
        message = _codec.encodeMethodCall(MethodCall(call.method, args));
      }
    }
    return _inner.send(channel, message);
  }

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) =>
      // ignore: deprecated_member_use
      _inner.handlePlatformMessage(channel, data, callback);

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _inner.setMessageHandler(channel, handler);
}
