import 'dart:convert';
import 'dart:io';

import 'audio.dart';
import 'pw_call_volume.dart' show RunCommand;

/// The EQ in PipeWire: the "camaro_eq" filter-chain node from pi/pipewire/60-camaro-eq.conf,
/// changed with pw-cli set-param.
class PwEq implements EqOutput {
  PwEq({RunCommand? run}) : _run = run ?? ((exe, args) => Process.run(exe, args));
  final RunCommand _run;
  int? _node;

  @override
  Future<void> apply(List<double> gains, double left, double right) async {
    _node ??= await _findNode();
    if (_node == null) throw const FileSystemException('the camaro_eq node is not running (pi/install-audio.sh)');
    final params = <String>[
      for (var i = 0; i < gains.length; i++) ...['"l${i + 1}:Gain" ${gains[i]}', '"r${i + 1}:Gain" ${gains[i]}'],
      '"lg:Mult" ${left.toStringAsFixed(4)}',
      '"rg:Mult" ${right.toStringAsFixed(4)}',
    ];
    final r = await _run('pw-cli', ['set-param', '$_node', 'Props', '{ params = [ ${params.join(' ')} ] }']);
    if (r.exitCode != 0 || '${r.stderr}'.contains('rror')) {
      _node = null; // restarted: look it up again next time
      throw ProcessException('pw-cli', ['set-param'], '${r.stderr}'.trim(), r.exitCode);
    }
  }

  @override
  Future<void> setMute(bool muted) async {
    final r = await _run('wpctl', ['set-mute', '@DEFAULT_AUDIO_SINK@', muted ? '1' : '0']);
    if (r.exitCode != 0) throw ProcessException('wpctl', ['set-mute'], '${r.stderr}'.trim(), r.exitCode);
  }

  Future<int?> _findNode() async {
    final r = await _run('pw-dump', []);
    if (r.exitCode != 0) return null;
    for (final o in jsonDecode('${r.stdout}') as List) {
      if (o is Map && o['type'] == 'PipeWire:Interface:Node' && o['info']?['props']?['node.name'] == 'camaro_eq') {
        return o['id'] as int;
      }
    }
    return null;
  }
}
