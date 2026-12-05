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
  Process? _writer;
  KnobMode _mode = KnobMode.media;
  String _volume = 'vol -';
  String? _accent;
  String _page = 'show volume';
  String _muted = 'muted off';
  String? _bright, _click;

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
        if (e != null) {
          _events.add(e);
        } else if (line.startsWith('touch:') || line.startsWith('screen:')) {
          debugPrint('Knob: $line'); // what the knob found at start-up
        }
      });
      cat.stderr.drain<void>();
      // Lines to the knob go through one long-running writer, so a fast turn's volume updates
      // reach it straight away. (Through the shell: dart:io's file writes try to seek or
      // truncate, which a tty refuses.)
      final writer = await Process.start('sh', ['-c', 'exec cat > "\$1"', 'sh', port]);
      writer.stdout.drain<void>();
      writer.stderr.transform(utf8.decoder).listen((e) => debugPrint('Knob: writing: ${e.trim()}'));
      _writer = writer;
      // Ask which firmware it runs (logged, for checking an update took), and set its screen.
      _send('ping');
      if (_accent != null) _send(_accent!);
      _send(_volume);
      _send(_page);
      _send(_muted);
      if (_bright != null) _send(_bright!);
      if (_click != null) _send(_click!);
      _send('mode ${_mode.name}');
      await cat.exitCode; // unplugged
      writer.kill();
      if (_cat == cat) {
        _cat = null;
        _writer = null;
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

  @override
  void setVolume(double? volume) {
    final line = volume == null ? 'vol -' : 'vol ${(volume.clamp(0.0, 1.0) * 100).round()}';
    if (line == _volume) return;
    _volume = line;
    _send(line);
  }

  @override
  void setAccent(int rgb) {
    final line = 'accent ${(rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    if (line == _accent) return;
    _accent = line;
    _send(line);
  }

  @override
  void setPage(String page) {
    final line = 'show $page';
    if (line == _page) return;
    _page = line;
    _send(line);
  }

  @override
  void setMuted(bool muted) => _set(muted ? 'muted on' : 'muted off', _muted, (l) => _muted = l);

  @override
  void setBrightness(double b) => _set('bright ${(b.clamp(0.1, 1.0) * 100).round()}', _bright, (l) => _bright = l);

  @override
  void setClick(bool on) => _set(on ? 'click on' : 'click off', _click, (l) => _click = l);

  /// Sends [line] if it changed (and keeps it, to send again on connect).
  void _set(String line, String? current, void Function(String) keep) {
    if (line == current) return;
    keep(line);
    _send(line);
  }

  /// Sends a line to the knob (if it's connected; everything is sent again on connect).
  void _send(String line) {
    try {
      _writer?.stdin.writeln(line);
    } catch (e) {
      debugPrint('Knob: sending "$line" failed: $e');
    }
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
    _writer?.kill();
    _events.close();
  }
}
