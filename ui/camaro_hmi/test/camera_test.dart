import 'dart:io';
import 'dart:typed_data';

import 'package:camaro_hmi/services/camera.dart';
import 'package:camaro_hmi/services/ffmpeg_camera.dart';
import 'package:flutter_test/flutter_test.dart';

/// A tiny fake "JPEG": SOI, a header segment whose payload contains FF D9, scan header, data with
/// stuffed FF 00 and a restart marker, EOI.
Uint8List fakeJpeg(int tag) => Uint8List.fromList([
  0xFF, 0xD8, //
  0xFF, 0xE0, 0x00, 0x06, 0xFF, 0xD9, tag, 0x00, // APP0 with FF D9 inside: not the end
  0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02, // start of scan
  0x11, 0xFF, 0x00, 0x22, 0xFF, 0xD3, 0x33, // data, stuffed FF, restart marker
  0xFF, 0xD9,
]);

void main() {
  group('MjpegSplitter', () {
    test('splits pictures, ignores marker-like bytes in headers and data', () {
      final a = fakeJpeg(1), b = fakeJpeg(2);
      final s = MjpegSplitter();
      final out = s.add([0x00, 0x42, ...a, ...b]);
      expect(out, [a, b]);
    });

    test('pictures split across chunks, one byte at a time', () {
      final a = fakeJpeg(1), b = fakeJpeg(2);
      final s = MjpegSplitter();
      final out = <Uint8List>[];
      for (final byte in [...a, 0x99, ...b]) {
        out.addAll(s.add([byte]));
      }
      expect(out, [a, b]);
    });

    test('recovers from a truncated picture', () {
      final a = fakeJpeg(1), b = fakeJpeg(2);
      final s = MjpegSplitter();
      expect(s.add([...a.sublist(0, 18), ...b]), [b]);
    });
  });

  final hasFfmpeg = Process.runSync('which', ['ffmpeg']).exitCode == 0;

  test('FfmpegCamera: falls back past a failing variant and shows pictures', () async {
    final cam = FfmpegCamera(
      findDevice: () async => 'test',
      variants: (_) => [
        ['-hide_banner', '-loglevel', 'error', '-f', 'v4l2', '-i', '/dev/does-not-exist', '-f', 'mjpeg', '-'],
        [
          '-hide_banner', '-loglevel', 'error', '-nostdin', '-re', //
          '-f', 'lavfi', '-i', 'testsrc=size=320x240:rate=30',
          '-c:v', 'copy', '-c:v', 'mjpeg', '-pix_fmt', 'yuvj420p', '-bsf:v', 'mjpeg2jpeg', '-f', 'mjpeg', '-',
        ],
      ],
      linger: const Duration(milliseconds: 200),
    );
    expect(cam.message, isNotNull);
    cam.watch();
    for (var i = 0; i < 200 && cam.frame == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(cam.frame, isNotNull, reason: cam.message);
    expect(cam.frame!.width, 320);
    expect(cam.message, isNull);
    expect(cam.variant, 1);

    // Stops after the last viewer leaves (plus linger).
    cam.unwatch();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(cam.frame, isNull);
    cam.dispose();
  }, skip: hasFfmpeg ? false : 'ffmpeg not installed');

  test('FfmpegCamera: no camera', () async {
    final cam = FfmpegCamera(findDevice: () async => null);
    cam.watch();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cam.message, 'Camera not connected');
    cam.dispose();
  });

  test('NoCameraService', () {
    expect(NoCameraService().message, 'Camera not connected');
  });
}
