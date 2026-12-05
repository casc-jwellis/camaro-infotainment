import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef RunCommand = Future<ProcessResult> Function(String exe, List<String> args);

/// Call volume as the loudness of the call audio itself: the PipeWire node that carries the
/// caller's voice from the phone (`bluez_input.<phone>.N`, hands-free profile), set with wpctl.
/// Raspberry Pi OS shows it as a playback stream (Stream/Output/Audio, profile
/// "headset-audio-gateway"); other setups as a source (Audio/Source, "headset-head-unit"). Used when the
/// telephony service has no speaker volume of its own.
class PwCallVolume {
  PwCallVolume({RunCommand? run}) : _run = run ?? Process.run;

  final RunCommand _run;
  int? _node;
  double? volume;
  double? _pending;
  bool _busy = false;

  /// Finds the call audio node (only there while a call's audio is connected) and reads its volume.
  Future<void> refresh({String? phoneAddress}) async {
    _node = await _findNode(phoneAddress);
    volume = _node == null ? null : await _get(_node!);
  }

  /// Forgets the node (call ended).
  void reset() {
    _node = null;
    volume = null;
    _pending = null;
  }

  /// Sets the volume (0..1). Knob turns come fast: one command at a time, the latest value wins.
  Future<void> set(double v, {String? phoneAddress}) async {
    if (_node == null) await refresh(phoneAddress: phoneAddress);
    if (_node == null) return;
    volume = v.clamp(0.0, 1.0);
    _pending = volume;
    if (_busy) return;
    _busy = true;
    while (_pending != null && _node != null) {
      final x = _pending!;
      _pending = null;
      try {
        final r = await _run('wpctl', ['set-volume', '$_node', x.toStringAsFixed(3)]);
        if (r.exitCode != 0) {
          debugPrint('Call volume: wpctl failed: ${r.stderr}');
          _node = null; // gone (call ended): look again next time
        }
      } catch (e) {
        debugPrint('Call volume: $e');
      }
    }
    _busy = false;
  }

  Future<int?> _findNode(String? phoneAddress) async {
    try {
      final r = await _run('pw-dump', []);
      if (r.exitCode != 0) return null;
      final objs = jsonDecode(r.stdout as String) as List<dynamic>;
      int? best;
      for (final o in objs) {
        if (o is! Map || o['type'] != 'PipeWire:Interface:Node') continue;
        final props = (o['info'] as Map?)?['props'] as Map?;
        if (props == null) continue;
        final cls = props['media.class'];
        final name = '${props['node.name'] ?? ''}';
        final profile = '${props['api.bluez5.profile'] ?? ''}';
        // The phone's voice coming in: a Bluetooth input that isn't the music (A2DP) stream.
        if (!name.startsWith('bluez_input.') || profile.startsWith('a2dp')) continue;
        if (cls != 'Audio/Source' && cls != 'Stream/Output/Audio') continue;
        if (phoneAddress != null && props['api.bluez5.address'] != null) {
          if ('${props['api.bluez5.address']}'.toUpperCase() != phoneAddress.toUpperCase()) continue;
        }
        best = o['id'] as int;
      }
      return best;
    } catch (e) {
      debugPrint('Call volume: pw-dump: $e');
      return null;
    }
  }

  Future<double?> _get(int node) async {
    try {
      final r = await _run('wpctl', ['get-volume', '$node']);
      final m = RegExp(r'Volume:\s*([0-9.]+)').firstMatch('${r.stdout}');
      return m == null ? null : double.tryParse(m[1]!);
    } catch (_) {
      return null;
    }
  }
}
