import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'knob.dart';

/// The knob over its USB serial port. Found by name (/dev/serial/by-id/...Camaro_Knob...) or
/// CAMARO_KNOB; reconnects when it's unplugged and plugged back in.
class SerialKnob implements KnobService {
  SerialKnob({Future<String?> Function()? findPort, this.retryEvery = const Duration(seconds: 2)})
    : _findPort = findPort ?? findKnobPort {
    unawaited(_connect());
  }

  final Future<String?> Function() _findPort;
  final Duration retryEvery;
  final _events = StreamController<KnobEvent>.broadcast();
  Process? _cat;
  String? _port;
  KnobMode _mode = KnobMode.media;
  Future<void> _writes = Future.value();

  /// The knob's firmware version ("camaro-knob 1.1"), once it has answered.
  String? firmware;
  Timer? _retry;
  bool _disposed = false;

  @override
  Stream<KnobEvent> get events => _events.stream;

  static Future<String?> findKnobPort() async {
    final env = Platform.environment['CAMARO_KNOB'];
    if (env != null && env.isNotEmpty) return env;
    final dir = Directory('/dev/serial/by-id');
    if (!dir.existsSync()) return null;
    for (final e in dir.listSync()) {
      if (e.path.contains('Camaro_Knob')) return e.path;
    }
    return null;
  }

  Future<void> _connect() async {
    _retry = null;
    if (_disposed) return;
    final port = await _findPort();
    if (port == null) return _retryLater();
    try {
      // Raw, no echo (an echoing tty bounces the knob's own output back to it), 115200 baud.
      final stty = await Process.run('stty', ['-F', port, '115200', 'raw', '-echo']);
      if (stty.exitCode != 0) throw ProcessException('stty', [port], '${stty.stderr}', stty.exitCode);
      final cat = await Process.start('cat', [port]);
      if (_disposed) {
        cat.kill();
        return;
      }
      _cat = cat;
      debugPrint('Knob: connected on $port');
      cat.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
        if (line.startsWith('pong ')) {
          firmware = line.substring(5).trim();
          debugPrint('Knob: firmware $firmware');
          if (firmware == 'camaro-knob 1.0') {
            debugPrint('Knob: old firmware (also types Tab/Enter): flash knob/ again');
          }
          return;
        }
        final e = KnobEvent.parse(line);
        if (e != null) _events.add(e);
      });
      cat.stderr.drain<void>();
      _port = port;
      // Ask which firmware it runs (logged, for checking an update took), and set its screen.
      _send('ping');
      _send('mode ${_mode.name}');
      await cat.exitCode; // unplugged
      if (_cat == cat) {
        _cat = null;
        _port = null;
        debugPrint('Knob: disconnected');
      }
    } catch (e) {
      debugPrint('Knob: $e');
    }
    _retryLater();
  }

  @override
  void setMode(KnobMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    _send('mode ${mode.name}');
  }

  /// Sends a line to the knob, one at a time, in order.
  void _send(String line) {
    final port = _port;
    if (port == null) return; // sent on connect
    _writes = _writes.then((_) async {
      try {
        // Through the shell: dart:io's file writes try to seek or truncate, which a tty refuses.
        final r = await Process.run('sh', ['-c', 'printf "%s\\n" "\$2" > "\$1"', 'sh', port, line]);
        if (r.exitCode != 0) throw ProcessException('sh', [port], '${r.stderr}', r.exitCode);
      } catch (e) {
        debugPrint('Knob: sending "$line" failed: $e');
      }
    });
  }

  void _retryLater() {
    if (_disposed) return;
    _retry = Timer(retryEvery, () => unawaited(_connect()));
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    _cat?.kill();
    _events.close();
  }
}
