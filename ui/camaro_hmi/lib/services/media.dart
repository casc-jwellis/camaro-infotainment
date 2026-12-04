import 'dart:async';

import 'package:flutter/foundation.dart';

enum MediaSource { bluetooth, library, video }

class Track {
  const Track(this.title, this.artist, this.album, this.length);
  final String title;
  final String artist;
  final String album;
  final Duration length;
}

/// Music/video playback. In the AGL build: Bluetooth A2DP/AVRCP via BlueZ, the local library via
/// MPD, video via GStreamer.
abstract class MediaService extends ChangeNotifier {
  MediaSource get source;
  bool get playing;
  Track? get current;
  Duration get position;
  double get volume; // 0..1
  List<Track> get queue;
  List<Track> get videos;
  int get index;

  /// False when the current source can't seek (Bluetooth/AVRCP).
  bool get canSeek;

  /// False when the current source has no volume control we can drive.
  bool get hasVolume;

  /// Name of the phone streaming over Bluetooth, if any.
  String? get btDeviceName;

  /// Shown instead of the player when there's nothing to show (e.g. no phone connected).
  String? get statusMessage;

  void setSource(MediaSource s);
  void playPause();
  void next();
  void previous();
  void seek(Duration d);
  void select(int i);
  void setVolume(double v);
}

class MockMediaService extends MediaService {
  MockMediaService() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!playing || current == null) return;
      position += const Duration(seconds: 1);
      if (position >= current!.length) {
        next();
      } else {
        notifyListeners();
      }
    });
  }

  late final Timer _timer;

  static const _phone = [
    Track('Open Road', 'The Small Blocks', 'Four on the Floor', Duration(minutes: 3, seconds: 41)),
    Track('Midnight Cruise', 'Bolero', 'Night Moves', Duration(minutes: 4, seconds: 12)),
    Track('Headers & Heartache', 'The Small Blocks', 'Four on the Floor', Duration(minutes: 2, seconds: 58)),
    Track('Rear Wheel Drive', 'Marina', 'Coastline', Duration(minutes: 3, seconds: 27)),
    Track('Sunday Drive', 'Nantucket', 'Slow Lane', Duration(minutes: 5, seconds: 3)),
  ];
  static const _library = [
    Track('Chrome Bumper Blues', 'Granada', 'Garage Sessions', Duration(minutes: 4, seconds: 33)),
    Track('Points & Condenser', 'Granada', 'Garage Sessions', Duration(minutes: 3, seconds: 9)),
    Track('Quarter Mile', 'Rally Sport', 'Strip', Duration(minutes: 2, seconds: 45)),
    Track('Big Block Lullaby', 'Rally Sport', 'Strip', Duration(minutes: 3, seconds: 52)),
    Track('Vinyl Top', 'Ermine', 'Hardtop', Duration(minutes: 4, seconds: 1)),
    Track('Dual Exhaust', 'Ermine', 'Hardtop', Duration(minutes: 3, seconds: 18)),
    Track('Drive-In', 'Butternut', 'Summer of 67', Duration(minutes: 3, seconds: 36)),
  ];
  static const _videos = [
    Track('Car show highlights', 'Recorded 2026', 'Video', Duration(minutes: 12, seconds: 4)),
    Track('Window kit install', 'Garage cam', 'Video', Duration(minutes: 24, seconds: 40)),
    Track('First drive with the L99', 'Dash cam', 'Video', Duration(minutes: 8, seconds: 15)),
    Track('Track day onboard', 'Dash cam', 'Video', Duration(minutes: 18, seconds: 52)),
  ];

  @override
  MediaSource source = MediaSource.bluetooth;
  @override
  bool playing = true;
  @override
  Duration position = const Duration(seconds: 47);
  @override
  double volume = 0.45;
  @override
  int index = 0;

  @override
  bool get canSeek => true;
  @override
  bool get hasVolume => true;
  @override
  String? get btDeviceName => 'Pixel 9 Pro';
  @override
  String? get statusMessage => null;

  @override
  List<Track> get queue => switch (source) {
    MediaSource.bluetooth => _phone,
    MediaSource.library => _library,
    MediaSource.video => _videos,
  };
  @override
  List<Track> get videos => _videos;
  @override
  Track? get current => queue.isEmpty ? null : queue[index % queue.length];

  @override
  void setSource(MediaSource s) {
    if (s == source) return;
    source = s;
    index = 0;
    position = Duration.zero;
    playing = s != MediaSource.video;
    notifyListeners();
  }

  @override
  void playPause() {
    playing = !playing;
    notifyListeners();
  }

  @override
  void next() => select(index + 1);

  @override
  void previous() {
    if (position > const Duration(seconds: 3)) {
      seek(Duration.zero);
    } else {
      select(index - 1);
    }
  }

  @override
  void seek(Duration d) {
    final len = current?.length ?? Duration.zero;
    position = d < Duration.zero ? Duration.zero : (d > len ? len : d);
    notifyListeners();
  }

  @override
  void select(int i) {
    index = i % queue.length;
    position = Duration.zero;
    playing = true;
    notifyListeners();
  }

  @override
  void setVolume(double v) {
    volume = v.clamp(0, 1);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
