import 'dart:io';

import 'camera.dart';
import 'ffmpeg_camera.dart';

/// USB camera through ffmpeg on Linux. CAMARO_MOCK=1: no camera.
CameraService createCameraService() {
  if (Platform.isLinux && Platform.environment['CAMARO_MOCK'] != '1') return FfmpegCamera();
  return NoCameraService();
}
