import 'dart:async';

import 'bluez_player.dart';
import 'media.dart';

/// Real Bluetooth music from the phone (BlueZ/AVRCP); Library and Video still come from [local]
/// (mock for now, MPD/GStreamer later).
class BluetoothMediaService extends MediaService {
  BluetoothMediaService(this._bt, this._local) {
    if (_local.playing) _local.playPause(); // the phone is the starting source
    _bt.addListener(notifyListeners);
    _local.addListener(notifyListeners);
    _bt.start();
    // Keep the progress bar moving; BlueZ only reports position when it changes state.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isBt && _bt.playing) notifyListeners();
    });
  }

  final BluezPlayer _bt;
  final MediaService _local;
  late final Timer _ticker;
  MediaSource _source = MediaSource.bluetooth;

  bool get _isBt => _source == MediaSource.bluetooth;

  @override
  MediaSource get source => _source;

  @override
  bool get playing => _isBt ? _bt.playing : _local.playing;

  @override
  Track? get current {
    if (!_isBt) return _local.current;
    if (!_bt.available) return null;
    return Track(
      _bt.title.isEmpty ? 'Bluetooth audio' : _bt.title,
      _bt.artist,
      _bt.album,
      Duration(milliseconds: _bt.durationMs),
    );
  }

  @override
  Duration get position => _isBt ? Duration(milliseconds: _bt.positionMs) : _local.position;

  @override
  double get volume => _isBt ? (_bt.volume ?? 0) / 127 : _local.volume;

  @override
  bool get hasVolume => _isBt ? _bt.volume != null : _local.hasVolume;

  @override
  bool get canSeek => !_isBt;

  @override
  List<Track> get queue => _isBt ? const [] : _local.queue;

  @override
  List<Track> get videos => _local.videos;

  @override
  int get index => _isBt ? 0 : _local.index;

  @override
  String? get btDeviceName => _bt.deviceName;

  @override
  String? get statusMessage {
    if (!_isBt || _bt.available) return null;
    if (_bt.error != null) return _bt.error;
    final name = _bt.deviceName;
    return name != null
        ? '$name is connected.\nStart music on the phone.'
        : 'No phone connected.\nPair your phone in Bluetooth settings.';
  }

  @override
  void setSource(MediaSource s) {
    if (s == _source) return;
    // Only one thing plays at a time.
    if (_isBt && _bt.playing) _bt.pause();
    if (!_isBt && _local.playing) _local.playPause();
    _source = s;
    if (!_isBt) _local.setSource(s);
    notifyListeners();
  }

  @override
  void playPause() {
    if (!_isBt) return _local.playPause();
    _bt.playing ? _bt.pause() : _bt.play();
  }

  @override
  void next() => _isBt ? _bt.next() : _local.next();

  @override
  void previous() => _isBt ? _bt.previous() : _local.previous();

  @override
  void seek(Duration d) {
    if (!_isBt) _local.seek(d);
  }

  @override
  void select(int i) {
    if (!_isBt) _local.select(i);
  }

  @override
  void setVolume(double v) => _isBt ? _bt.setVolume((v * 127).round()) : _local.setVolume(v);

  @override
  void dispose() {
    _ticker.cancel();
    _bt.removeListener(notifyListeners);
    _local.removeListener(notifyListeners);
    _bt.dispose();
    _local.dispose();
    super.dispose();
  }
}
