import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'app_state.dart';
import 'volume_memory.dart';

/// An EQ preset: gains in dB for the five bands (80 Hz shelf, 250 Hz, 1 kHz, 3.5 kHz, 10 kHz
/// shelf; see pi/pipewire/60-camaro-eq.conf).
class EqPreset {
  const EqPreset(this.name, this.gains);
  final String name;
  final List<double> gains;
}

const eqBands = ['80', '250', '1k', '3.5k', '10k'];

const eqPresets = [
  EqPreset('Flat', [0, 0, 0, 0, 0]),
  EqPreset('Bass Boost', [6, 3, 0, 0, 0]),
  EqPreset('Rock', [4, 1, -1, 2, 4]),
  EqPreset('Pop', [-1, 2, 3, 1, -1]),
  EqPreset('Vocal', [-2, -1, 3, 3, 0]),
  EqPreset('Jazz', [3, 2, -1, 1, 2]),
  EqPreset('Classical', [2, 0, 0, 1, 3]),
  EqPreset('Loudness', [5, 1, 0, 1, 4]),
  EqPreset('Treble Boost', [0, 0, 0, 3, 6]),
];

/// "Center", "20% L", "35% R" (balance) or "Rear" / "Front" (fade).
String balanceLabel(double v, [String neg = 'L', String pos = 'R']) {
  if (v.abs() < 0.025) return 'Center';
  return '${(v.abs() * 100).round()}% ${v < 0 ? neg : pos}';
}

/// Where the sound processing happens (PipeWire on the Pi).
abstract class EqOutput {
  /// Band gains in dB, and a linear level per channel (left, right).
  Future<void> apply(List<double> gains, double left, double right);

  /// Mutes / unmutes the speakers.
  Future<void> setMute(bool muted);
}

class NoEqOutput implements EqOutput {
  @override
  Future<void> apply(List<double> gains, double left, double right) async {}
  @override
  Future<void> setMute(bool muted) async {}
}

/// Applies the EQ preset, balance and music mute from [AppState] to the sound, and keeps the
/// settings (EQ, balance, fade, screen and knob brightness, knob click) on disk so they survive
/// restarts.
class AudioSettings {
  AudioSettings({required this.app, EqOutput? output, VolumeStore? store, this.retryEvery = const Duration(seconds: 5)})
    : _output = output ?? NoEqOutput(),
      _store = store ?? MemoryVolumeStore() {
    unawaited(_load());
  }

  final AppState app;
  final EqOutput _output;
  final VolumeStore _store;
  final Duration retryEvery;
  bool _loaded = false, _disposed = false;
  String? _applied, _saved;
  Timer? _save, _retry;

  Future<void> _load() async {
    try {
      final v = await _store.load();
      app.update((s) {
        if (v['eq'] != null) s.eqPreset = v['eq']!.round().clamp(0, eqPresets.length - 1);
        if (v['balance'] != null) s.balance = v['balance']!.clamp(-1.0, 1.0);
        if (v['fade'] != null) s.fade = v['fade']!.clamp(-1.0, 1.0);
        if (v['brightness'] != null) s.brightness = v['brightness']!.clamp(0.1, 1.0);
        if (v['knobBrightness'] != null) s.knobBrightness = v['knobBrightness']!.clamp(0.1, 1.0);
        if (v['knobClick'] != null) s.knobClick = v['knobClick']! > 0;
        s.musicMuted = false;
      });
    } catch (e) {
      debugPrint('Audio settings: $e');
    }
    if (_disposed) return;
    _loaded = true;
    _saved = _key;
    app.addListener(_changed);
    unawaited(_output.setMute(false).catchError((Object e) => debugPrint('Mute: $e')));
    _changed();
  }

  String get _key =>
      '${app.eqPreset} ${app.balance} ${app.fade} ${app.brightness} ${app.knobBrightness} ${app.knobClick}';
  String get _sound => '${app.eqPreset} ${app.balance}';
  bool _mutedApplied = false;

  void _changed() {
    if (!_loaded || _disposed) return;
    final key = _key;
    if (key != _saved) {
      _save?.cancel();
      _save = Timer(const Duration(seconds: 1), _write);
    }
    if (_sound != _applied) unawaited(_apply());
    if (app.musicMuted != _mutedApplied) {
      _mutedApplied = app.musicMuted;
      unawaited(_output.setMute(app.musicMuted).catchError((Object e) => debugPrint('Mute: $e')));
    }
  }

  bool _busy = false;
  Future<void> _apply() async {
    if (_busy) return; // the latest values are applied when the current call returns
    _busy = true;
    try {
      while (!_disposed && _applied != _sound) {
        final key = _sound;
        final gains = eqPresets[app.eqPreset].gains;
        // Headroom so boosted bands don't clip loud music: half the largest boost.
        final pre = pow(10, -0.5 * gains.reduce(max).clamp(0, 12) / 20).toDouble();
        final b = app.balance;
        try {
          await _output.apply(gains, pre * (b > 0 ? 1 - b : 1), pre * (b < 0 ? 1 + b : 1));
          _applied = key;
        } catch (e) {
          debugPrint('EQ: $e');
          _retry?.cancel();
          _retry = Timer(retryEvery, _changed); // the EQ may not be running yet
          break;
        }
      }
    } finally {
      _busy = false;
    }
  }

  void _write() {
    _save = null;
    final key = _key;
    unawaited(
      _store
          .save({
            'eq': app.eqPreset.toDouble(),
            'balance': app.balance,
            'fade': app.fade,
            'brightness': app.brightness,
            'knobBrightness': app.knobBrightness,
            'knobClick': app.knobClick ? 1 : 0,
          })
          .then((_) => _saved = key, onError: (Object e) => debugPrint('Audio settings: saving failed: $e')),
    );
  }

  void dispose() {
    _disposed = true;
    app.removeListener(_changed);
    _retry?.cancel();
    if (_save != null) {
      _save!.cancel();
      _write();
    }
  }
}
