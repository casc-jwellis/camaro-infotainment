import 'dart:async';

import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../services/knob.dart';
import '../services/phone.dart';
import '../theme.dart';

/// Acts on the control knob: turn = volume (with a volume bar on screen), press = play/pause or
/// answer an incoming call, hold = hang up / decline. Sits in the shell's top Stack.
class KnobControl extends StatefulWidget {
  const KnobControl({super.key});

  /// Volume change per knob click (0..1 scale): about 33 clicks from silent to full.
  static const step = 0.03;

  @override
  State<KnobControl> createState() => _KnobControlState();
}

class _KnobControlState extends State<KnobControl> {
  StreamSubscription<KnobEvent>? _sub;
  KnobService? _knob;
  Timer? _hide;
  bool _show = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final knob = Hmi.of(context).knob;
    if (knob != _knob) {
      _sub?.cancel();
      _knob = knob;
      _sub = knob.events.listen(_onEvent);
    }
  }

  void _onEvent(KnobEvent e) {
    final hmi = Hmi.of(context);
    final media = hmi.media, phone = hmi.phone;
    switch (e.action) {
      case KnobAction.turn:
        if (media.hasVolume) media.setVolume((media.volume + e.steps * KnobControl.step).clamp(0.0, 1.0));
        _hide?.cancel();
        _hide = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) setState(() => _show = false);
        });
        setState(() => _show = true);
      case KnobAction.press:
        if (phone.state == CallState.incoming) {
          phone.answer();
        } else if (phone.state == CallState.idle) {
          media.playPause();
        }
      case KnobAction.hold:
        if (phone.state != CallState.idle) phone.hangUp();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = Hmi.of(context).media;
    final accent = Theme.of(context).colorScheme.primary;
    return Positioned(
      top: 72,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: AnimatedOpacity(
            opacity: _show ? 1 : 0,
            duration: const Duration(milliseconds: 150),
            child: ListenableBuilder(
              listenable: media,
              builder: (context, _) {
                final v = media.volume;
                return Container(
                  width: 360,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: HmiColors.surfaceHi,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)],
                  ),
                  child: media.hasVolume
                      ? Row(
                          children: [
                            Icon(
                              v == 0
                                  ? Icons.volume_off_rounded
                                  : (v < 0.5 ? Icons.volume_down_rounded : Icons.volume_up_rounded),
                              size: 30,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: v,
                                  minHeight: 12,
                                  color: accent,
                                  backgroundColor: HmiColors.outline,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            SizedBox(
                              width: 48,
                              child: Text(
                                '${(v * 100).round()}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        )
                      : const Row(
                          children: [
                            Icon(Icons.volume_off_rounded, size: 30, color: HmiColors.textDim),
                            SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                'No volume control for this source',
                                style: TextStyle(fontSize: 17, color: HmiColors.textDim),
                              ),
                            ),
                          ],
                        ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
