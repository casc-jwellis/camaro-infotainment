import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// The backup camera. Views call [watch] while they're on screen and [unwatch] when they go.
abstract class CameraService extends ChangeNotifier {
  /// Latest picture, or null while there's none. Owned by the service: draw it, don't dispose it.
  ui.Image? get frame;

  /// Why there's no picture (shown over the placeholder), or null while live.
  String? get message;

  void watch();
  void unwatch();
}

/// No camera (web preview, tests, CAMARO_MOCK=1).
class NoCameraService extends CameraService {
  @override
  ui.Image? get frame => null;
  @override
  String? get message => 'Camera not connected';
  @override
  void watch() {}
  @override
  void unwatch() {}
}

/// Cuts a Motion-JPEG byte stream into whole JPEG pictures. Walks the JPEG segments rather than
/// searching for the end marker, so marker-like bytes inside headers can't split a picture.
class MjpegSplitter {
  static const _maxFrame = 8 << 20;

  Uint8List _buf = Uint8List(1 << 16);
  int _len = 0;
  int _pos = 0; // parse position
  int _start = -1; // start of the current picture, -1 while looking for one
  bool _scan = false; // inside compressed image data

  /// Adds bytes; returns the pictures they complete.
  List<Uint8List> add(List<int> chunk) {
    _append(chunk);
    final out = <Uint8List>[];
    while (true) {
      if (_start < 0) {
        var i = _pos;
        while (i + 1 < _len && !(_buf[i] == 0xFF && _buf[i + 1] == 0xD8)) {
          i++;
        }
        if (i + 1 >= _len) {
          _pos = i;
          break;
        }
        _start = i;
        _pos = i + 2;
        _scan = false;
        continue;
      }
      if (_scan) {
        // Compressed data: 0xFF is followed by 0x00 (stuffing) or a restart marker; anything else
        // is a real marker and ends the data.
        var i = _pos;
        var found = false;
        while (i + 1 < _len) {
          if (_buf[i] == 0xFF) {
            final m = _buf[i + 1];
            if (m == 0xFF) {
              i++;
              continue;
            }
            if (m == 0x00 || (m >= 0xD0 && m <= 0xD7)) {
              i += 2;
              continue;
            }
            found = true;
            break;
          }
          i++;
        }
        _pos = i;
        if (!found) break;
        _scan = false;
        continue;
      }
      if (_pos + 1 >= _len) break;
      if (_buf[_pos] != 0xFF) {
        _lost();
        continue;
      }
      final m = _buf[_pos + 1];
      if (m == 0xFF) {
        _pos++; // fill byte
      } else if (m == 0xD9) {
        out.add(Uint8List.fromList(Uint8List.sublistView(_buf, _start, _pos + 2)));
        _pos += 2;
        _start = -1;
      } else if (m == 0xD8) {
        _start = _pos; // a new picture before the old one ended: drop the old one
        _pos += 2;
      } else if ((m >= 0xD0 && m <= 0xD7) || m == 0x01) {
        _pos += 2;
      } else {
        if (_pos + 3 >= _len) break;
        final segLen = (_buf[_pos + 2] << 8) | _buf[_pos + 3];
        if (segLen < 2) {
          _lost();
          continue;
        }
        _pos += 2 + segLen;
        if (m == 0xDA) _scan = true; // start of scan: compressed data follows the header
        if (_pos > _len) break;
      }
    }
    if (_start >= 0 && _len - _start > _maxFrame) _lost();
    _compact();
    return out;
  }

  // Garbage: look for the next picture after the bad one's start.
  void _lost() {
    _pos = _start + 1;
    _start = -1;
    _scan = false;
  }

  void _append(List<int> chunk) {
    if (_len + chunk.length > _buf.length) {
      var size = _buf.length;
      while (size < _len + chunk.length) {
        size *= 2;
      }
      _buf = Uint8List(size)..setRange(0, _len, _buf);
    }
    _buf.setRange(_len, _len + chunk.length, chunk);
    _len += chunk.length;
  }

  void _compact() {
    final keep = _start >= 0 ? _start : (_pos < _len ? _pos : _len);
    if (keep == 0) return;
    _buf.setRange(0, _len - keep, _buf, keep);
    _len -= keep;
    _pos -= keep;
    if (_start >= 0) _start -= keep;
  }
}
