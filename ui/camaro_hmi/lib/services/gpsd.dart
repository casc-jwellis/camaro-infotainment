import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'gps.dart';

/// The GPS through gpsd (localhost:2947). gpsd finds the USB receiver; this keeps reconnecting
/// if gpsd isn't running yet.
class GpsdGps extends GpsService {
  GpsdGps({this.host = '127.0.0.1', this.port = 2947}) {
    _connect();
  }

  final String host;
  final int port;
  final _parser = GpsdParser();
  Socket? _socket;
  Timer? _retry;
  Timer? _stale;
  bool _disposed = false;

  @override
  GpsFix? get fix => _parser.fix;
  @override
  bool get hasReceiver => _parser.hasReceiver;
  @override
  int get satellites => _parser.satellites;

  Future<void> _connect() async {
    if (_disposed) return;
    try {
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 3));
      if (_disposed) {
        s.destroy();
        return;
      }
      _socket = s;
      s.write('?WATCH={"enable":true,"json":true};\n');
      s.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).listen(
        _line,
        onError: (_) => _lost(),
        onDone: _lost,
        cancelOnError: true,
      );
    } catch (_) {
      _lost();
    }
  }

  void _line(String line) {
    Object? j;
    try {
      j = jsonDecode(line);
    } catch (_) {
      return;
    }
    if (j is! Map<String, Object?>) return;
    if (_parser.line(j)) {
      if (j['class'] == 'TPV' && _parser.fix != null) {
        // A position more than 5 s old isn't where the car is any more.
        _stale?.cancel();
        _stale = Timer(const Duration(seconds: 5), () {
          _parser.fix = null;
          notifyListeners();
        });
      }
      notifyListeners();
    }
  }

  void _lost() {
    _socket?.destroy();
    _socket = null;
    if (_parser.fix != null || _parser.hasReceiver) {
      _parser
        ..fix = null
        ..hasReceiver = false
        ..satellites = 0;
      if (!_disposed) notifyListeners();
    }
    _retry?.cancel();
    if (!_disposed) _retry = Timer(const Duration(seconds: 5), _connect);
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _stale?.cancel();
    _socket?.destroy();
    super.dispose();
  }
}
