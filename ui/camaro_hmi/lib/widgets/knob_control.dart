import 'dart:async';

import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../services/knob.dart';
import '../services/phone.dart';
import '../theme.dart';

/// Acts on the control knob: turn = volume of what's playing (the call during a call, else the
/// music) with a volume bar on screen; press = play/pause, answer an incoming call, or hang up
/// during a call; hold = hang up / decline. Keeps the knob's own screen showing what a press
/// will do and the volume it controls (in the app's accent color). Sits in the shell's top Stack.
class KnobControl extends StatefulWidget {
  const KnobControl({super.key});

  /// Music volume change per knob click (0..1 scale): about 33 clicks from silent to full.
  static const step = 0.03;

  @override
  State<KnobControl> createState() => _KnobControlState();
}

class _KnobControlState extends State<KnobControl> {
  StreamSubscription<KnobEvent>? _sub;
  KnobService? _knob;
  Listenable? _watching;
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
    final hmi = Hmi.of(context);
    _watching?.removeListener(_updateKnob);
    _watching = Listenable.merge([hmi.phone, hmi.media, hmi.app])..addListener(_updateKnob);
    _updateKnob();
  }

  /// Keeps the knob's screen in step: what a press does, the volume a turn changes, the accent.
  void _updateKnob() {
    if (!mounted) return;
    final hmi = Hmi.of(context);
    final knob = hmi.knob, phone = hmi.phone, media = hmi.media;
    knob.setAccent(hmi.app.accent.color.toARGB32() & 0xFFFFFF);
    knob.setVolume(phone.state != CallState.idle ? phone.callVolume : (media.hasVolume ? media.volume : null));
    knob.setMode(switch (phone.state) {
      CallState.incoming => KnobMode.ring,
      CallState.dialing || CallState.active => KnobMode.call,
      CallState.idle => KnobMode.media,
    });
  }

  void _onEvent(KnobEvent e) {
    final hmi = Hmi.of(context);
    final media = hmi.media, phone = hmi.phone;
    switch (e.action) {
      case KnobAction.turn:
        hmi.volumes.userAdjusted();
        if (phone.state != CallState.idle) {
          phone.stepCallVolume(e.steps);
        } else if (media.hasVolume) {
          media.setVolume((media.volume + e.steps * KnobControl.step).clamp(0.0, 1.0));
        }
        _hide?.cancel();
        _hide = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) setState(() => _show = false);
        });
        setState(() => _show = true);
      case KnobAction.press:
        switch (phone.state) {
          case CallState.incoming:
            phone.answer();
          case CallState.dialing || CallState.active:
            phone.hangUp();
          case CallState.idle:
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
    _watching?.removeListener(_updateKnob);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final media = hmi.media, phone = hmi.phone;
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
              listenable: Listenable.merge([media, phone]),
              builder: (context, _) {
                final inCall = phone.state != CallState.idle;
                final v = inCall ? phone.callVolume : (media.hasVolume ? media.volume : null);
                return Container(
                  width: 380,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: HmiColors.surfaceHi,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)],
                  ),
                  child: Row(
                    children: [
                      Icon(
                        inCall
                            ? Icons.phone_in_talk_rounded
                            : (v == null || v == 0
                                  ? Icons.volume_off_rounded
                                  : (v < 0.5 ? Icons.volume_down_rounded : Icons.volume_up_rounded)),
                        size: 30,
                        color: v == null ? HmiColors.textDim : null,
                      ),
                      const SizedBox(width: 14),
                      if (v == null)
                        Expanded(
                          child: Text(
                            inCall ? 'No call volume control' : 'No volume control for this source',
                            style: const TextStyle(fontSize: 17, color: HmiColors.textDim),
                          ),
                        )
                      else ...[
                        if (inCall) ...[
                          const Text('Call', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: v,
                              minHeight: 12,
                              color: inCall ? HmiColors.ok : accent,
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
