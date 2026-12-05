import 'dart:async';

import 'package:flutter/foundation.dart';

import 'media.dart';
import 'phone.dart';

/// Where the remembered volumes are kept between runs.
abstract class VolumeStore {
  Future<Map<String, double>> load();
  Future<void> save(Map<String, double> volumes);
}

/// Kept in memory only (tests, web).
class MemoryVolumeStore implements VolumeStore {
  MemoryVolumeStore([Map<String, double>? volumes]) : volumes = {...?volumes};
  final Map<String, double> volumes;
  @override
  Future<Map<String, double>> load() async => {...volumes};
  @override
  Future<void> save(Map<String, double> v) async => volumes
    ..clear()
    ..addAll(v);
}

/// Remembers the music volume and the call volume separately, and puts each back when its mode
/// returns: the music volume when a call ends or the phone's music (re)connects, the call volume
/// when a call starts. Kept on disk, so it survives restarts of the Pi and the knob.
///
/// Phones change the volume on their own around calls and reconnects, so for a while after each
/// of those ([restoreFor]) the remembered value is put back whenever it drifts. Outside those
/// windows, or once the user turns the knob or moves the slider ([userAdjusted]), changes are
/// the user's and are remembered.
class VolumeMemory {
  VolumeMemory({
    required this.media,
    required this.phone,
    VolumeStore? store,
    this.restoreFor = const Duration(seconds: 10),
  }) : _store = store ?? MemoryVolumeStore() {
    media.addListener(_changed);
    phone.addListener(_changed);
    unawaited(_load());
  }

  final MediaService media;
  final PhoneService phone;
  final VolumeStore _store;
  final Duration restoreFor;

  /// The remembered volumes (0..1), null until known.
  double? mediaVolume, callVolume;

  bool _loaded = false, _disposed = false;
  bool _hadMediaVolume = false;
  CallState _state = CallState.idle;
  Timer? _mediaRestore, _callRestore, _save;

  bool get _restoringMedia => _mediaRestore?.isActive ?? false;
  bool get _restoringCall => _callRestore?.isActive ?? false;
  static bool _inCall(CallState s) => s == CallState.dialing || s == CallState.active;

  Future<void> _load() async {
    try {
      final v = await _store.load();
      mediaVolume ??= v['media'];
      callVolume ??= v['call'];
    } catch (e) {
      debugPrint('Volumes: $e');
    }
    if (_disposed) return;
    _loaded = true;
    _state = phone.state;
    _hadMediaVolume = media.hasVolume;
    if (_state == CallState.idle) {
      _startMediaRestore();
    } else if (_inCall(_state)) {
      _startCallRestore();
    }
    _changed();
  }

  /// The user changed the volume (knob, slider): stop putting the old one back.
  void userAdjusted() {
    _mediaRestore?.cancel();
    _callRestore?.cancel();
  }

  void _startMediaRestore() {
    _callRestore?.cancel();
    _mediaRestore?.cancel();
    if (mediaVolume != null) _mediaRestore = Timer(restoreFor, _changed);
  }

  void _startCallRestore() {
    _mediaRestore?.cancel();
    _callRestore?.cancel();
    if (callVolume != null) _callRestore = Timer(restoreFor, _changed);
  }

  void _changed() {
    if (!_loaded || _disposed) return;
    final s = phone.state;
    if (s != _state) {
      final was = _state;
      _state = s;
      if (s == CallState.idle) {
        _startMediaRestore(); // call over: music volume back
      } else if (_inCall(s) && !_inCall(was)) {
        _startCallRestore(); // call starting: call volume back
      } else if (was == CallState.idle) {
        _mediaRestore?.cancel(); // ringing
      }
    }
    final has = media.hasVolume;
    if (has && !_hadMediaVolume && s == CallState.idle) _startMediaRestore(); // music (re)connected
    _hadMediaVolume = has;

    if (s == CallState.idle) {
      if (!has) return;
      if (_restoringMedia) {
        if ((media.volume - mediaVolume!).abs() > 0.005) media.setVolume(mediaVolume!);
      } else {
        _remember(media: media.volume);
      }
    } else if (_inCall(s)) {
      final v = phone.callVolume;
      if (v == null) return; // call audio not found yet
      if (_restoringCall) {
        if ((v - callVolume!).abs() > 0.005) phone.setCallVolume(callVolume!);
      } else {
        _remember(call: v);
      }
    }
  }

  void _remember({double? media, double? call}) {
    if (media != null && media != mediaVolume) {
      mediaVolume = media;
    } else if (call != null && call != callVolume) {
      callVolume = call;
    } else {
      return;
    }
    _save?.cancel();
    _save = Timer(const Duration(seconds: 1), _write);
  }

  void _write() {
    _save = null;
    unawaited(
      _store
          .save({'media': ?mediaVolume, 'call': ?callVolume})
          .catchError((Object e) => debugPrint('Volumes: saving failed: $e')),
    );
  }

  void dispose() {
    _disposed = true;
    media.removeListener(_changed);
    phone.removeListener(_changed);
    _mediaRestore?.cancel();
    _callRestore?.cancel();
    if (_save != null) {
      _save!.cancel();
      _write();
    }
  }
}
