import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'camera.dart';

/// A USB (UVC) camera read through ffmpeg as Motion-JPEG. Runs only while something watches it,
/// plus [linger] afterwards so going in and out of reverse is instant.
class FfmpegCamera extends CameraService {
  FfmpegCamera({
    Future<String?> Function()? findDevice,
    List<List<String>> Function(String device)? variants,
    this.ffmpeg = 'ffmpeg',
    this.linger = const Duration(seconds: 30),
    this.retryEvery = const Duration(seconds: 2),
    this.stallAfter = const Duration(seconds: 3),
  }) : _findDevice = findDevice ?? findUsbCamera,
       _variants = variants ?? ffmpegVariants;

  final String ffmpeg;
  final Duration linger;
  final Duration retryEvery;
  final Duration stallAfter;
  final Future<String?> Function() _findDevice;
  final List<List<String>> Function(String device) _variants;

  /// The camera: CAMARO_CAMERA if set, else the first USB camera.
  static Future<String?> findUsbCamera() async {
    final env = Platform.environment['CAMARO_CAMERA'];
    if (env != null && env.isNotEmpty) return env;
    final dir = Directory('/dev/v4l/by-id');
    if (!dir.existsSync()) return null;
    final cams = dir.listSync().map((e) => e.path).where((p) => p.endsWith('-video-index0')).toList()..sort();
    return cams.isEmpty ? null : cams.first;
  }

  /// Ways to get MJPEG out of the camera, cheapest first: pass the camera's own MJPEG through
  /// (adding the tables some webcams leave out), re-encode its MJPEG, or encode its raw video.
  static List<List<String>> ffmpegVariants(String device) {
    final size = Platform.environment['CAMARO_CAMERA_SIZE'] ?? '1280x720';
    final input = [
      '-hide_banner', '-loglevel', 'error', '-nostdin', //
      '-fflags', 'nobuffer', '-flags', 'low_delay', '-f', 'v4l2', '-video_size', size, '-framerate', '30',
    ];
    const encode = ['-c:v', 'mjpeg', '-pix_fmt', 'yuvj420p', '-q:v', '5', '-f', 'mjpeg', '-'];
    return [
      [...input, '-input_format', 'mjpeg', '-i', device, '-c:v', 'copy', '-bsf:v', 'mjpeg2jpeg', '-f', 'mjpeg', '-'],
      [...input, '-input_format', 'mjpeg', '-i', device, ...encode],
      [...input, '-i', device, ...encode],
    ];
  }

  ui.Image? _frame;
  String? _message = 'Starting camera…';
  int _viewers = 0;
  bool _disposed = false;

  Process? _proc;
  int _variant = 0;
  int _good = 0; // pictures shown from the current process
  int _bad = 0; // pictures that wouldn't decode in a row
  String _lastError = '';
  Timer? _lingerTimer;
  Timer? _retryTimer;
  Timer? _stallTimer;
  Uint8List? _pending;
  bool _decoding = false;

  /// Which ffmpeg variant is working (debugging / tests).
  int get variant => _variant;

  @override
  ui.Image? get frame => _frame;

  @override
  String? get message => _message;

  @override
  void watch() {
    _viewers++;
    _lingerTimer?.cancel();
    if (_proc == null && _retryTimer == null) unawaited(_start());
  }

  @override
  void unwatch() {
    if (_viewers == 0) return;
    if (--_viewers == 0) {
      _lingerTimer = Timer(linger, _stop);
    }
  }

  Future<void> _start() async {
    _retryTimer = null;
    if (_disposed || _viewers == 0 && (_lingerTimer == null || !_lingerTimer!.isActive)) return;
    final device = await _findDevice();
    if (_disposed) return;
    if (device == null) {
      _show(null, 'Camera not connected');
      _retryLater();
      return;
    }
    final args = _variants(device);
    if (_variant >= args.length) _variant = 0;
    final Process p;
    try {
      p = await Process.start(ffmpeg, args[_variant]);
    } on ProcessException {
      _show(null, 'Camera needs ffmpeg:\nsudo apt install ffmpeg');
      _retryLater();
      return;
    }
    if (_disposed) {
      p.kill();
      return;
    }
    _proc = p;
    _good = 0;
    _bad = 0;
    _lastError = '';
    final splitter = MjpegSplitter();
    _armStall();
    p.stdout.listen((chunk) {
      for (final jpeg in splitter.add(chunk)) {
        _onPicture(jpeg);
      }
    });
    p.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((l) {
      if (l.trim().isNotEmpty) _lastError = l.trim();
    });
    unawaited(p.exitCode.then((code) => _exited(p, code)));
  }

  void _exited(Process p, int code) {
    if (_proc != p) return; // stopped on purpose
    _proc = null;
    _stallTimer?.cancel();
    if (_disposed) return;
    if (_good == 0) {
      // This way of reading the camera doesn't work: try the next one.
      debugPrint('Camera: ffmpeg variant $_variant failed ($code): $_lastError');
      _variant++;
      if (_variant < _variants('').length) {
        unawaited(_start());
        return;
      }
      _variant = 0;
      _show(null, _lastError.isEmpty ? 'Camera error' : 'Camera error:\n$_lastError');
    } else {
      _show(null, 'Camera disconnected');
    }
    _retryLater();
  }

  void _retryLater() {
    if (_disposed || _viewers == 0) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(retryEvery, () => unawaited(_start()));
  }

  // A camera that stops sending (unplugged mid-stream, hung driver): restart ffmpeg.
  void _armStall() {
    _stallTimer?.cancel();
    _stallTimer = Timer(stallAfter + (_good == 0 ? stallAfter : Duration.zero), () {
      debugPrint('Camera: no picture for a while, restarting');
      _proc?.kill();
    });
  }

  void _onPicture(Uint8List jpeg) {
    _pending = jpeg; // only the newest picture matters
    if (!_decoding) unawaited(_decodeLoop());
  }

  Future<void> _decodeLoop() async {
    _decoding = true;
    while (_pending != null && !_disposed) {
      final bytes = _pending!;
      _pending = null;
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        final fi = await codec.getNextFrame();
        codec.dispose();
        if (_disposed || _proc == null) {
          fi.image.dispose();
          continue;
        }
        _good++;
        _bad = 0;
        _armStall();
        _show(fi.image, null);
      } catch (e) {
        if (++_bad == 10) {
          debugPrint('Camera: pictures won\'t decode ($e), trying another way');
          _good = 0;
          _proc?.kill(); // _exited moves on to the next variant
        }
      }
    }
    _decoding = false;
  }

  void _show(ui.Image? image, String? message) {
    final old = _frame;
    _frame = image;
    _message = message;
    notifyListeners();
    old?.dispose();
  }

  void _stop() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _stallTimer?.cancel();
    final p = _proc;
    _proc = null;
    p?.kill();
    _pending = null;
    if (!_disposed) _show(null, 'Starting camera…');
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _lingerTimer?.cancel();
    _stop();
    _frame?.dispose();
    _frame = null;
    super.dispose();
  }
}
