import 'dart:async';

import 'package:flutter/material.dart';

import '../services/audio.dart';
import '../services/hmi.dart';
import '../services/knob.dart';
import '../services/phone.dart';
import '../theme.dart';

/// What turning the knob adjusts (outside calls). Swipe up / down on the knob's screen to change
/// it; it goes back to volume after [KnobControl.backToVolume] without use.
enum KnobFunction { volume, eq, balance, screenBrightness, knobBrightness }

/// Acts on the control knob:
///  * turn = volume of what's playing (the call during a call, else the music), or the EQ preset /
///    balance / screen or knob brightness after swiping up;
///  * press = play/pause, answer an incoming call, or hang up during a call; hold = hang up;
///  * on its touch screen: swipe up / down = what a turn adjusts (swipe down while ringing =
///    decline), swipe right / left = next / previous track, tap = mute the music (the microphone
///    during a call).
/// Shows what changed on screen, and keeps the knob's own screen showing what a press will do
/// and what a turn adjusts.
/// Sits in the shell's top Stack.
class KnobControl extends StatefulWidget {
  const KnobControl({super.key});

  /// Music volume change per knob click (0..1 scale): about 33 clicks from silent to full.
  static const step = 0.03;

  /// Balance and brightness change per click.
  static const balanceStep = 0.05;

  static const backToVolume = Duration(seconds: 10);

  @override
  State<KnobControl> createState() => _KnobControlState();
}

class _KnobControlState extends State<KnobControl> {
  StreamSubscription<KnobEvent>? _sub;
  KnobService? _knob;
  Listenable? _watching;
  Timer? _hide, _back;
  bool _show = false;
  bool _showMute = false; // the toast shows the mute state (after a tap)
  KnobFunction _function = KnobFunction.volume;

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

  /// Keeps the knob's screen in step: what a press does, what a turn changes, the accent.
  void _updateKnob() {
    if (!mounted) return;
    final hmi = Hmi.of(context);
    final knob = hmi.knob, phone = hmi.phone, media = hmi.media, app = hmi.app;
    // A call unmutes the speakers (the call is heard through them).
    if (phone.state != CallState.idle && app.musicMuted) app.update((s) => s.musicMuted = false);
    knob.setAccent(app.accent.color.toARGB32() & 0xFFFFFF);
    knob.setBrightness(app.knobBrightness);
    knob.setClick(app.knobClick);
    knob.setMuted(phone.state == CallState.idle ? app.musicMuted : phone.muted);
    knob.setVolume(phone.state != CallState.idle ? phone.callVolume : (media.hasVolume ? media.volume : null));
    knob.setPage(switch (_function) {
      KnobFunction.volume => 'volume',
      KnobFunction.eq =>
        'eq ${app.eqPreset} ${eqPresets.length} '
            '${eqPresets[app.eqPreset].gains.map((g) => g.round()).join(',')} ${eqPresets[app.eqPreset].name}',
      KnobFunction.balance => 'balance ${(app.balance * 100).round()}',
      KnobFunction.screenBrightness => 'brightness ${(app.brightness * 100).round()}',
      KnobFunction.knobBrightness => 'knob ${(app.knobBrightness * 100).round()}',
    });
    knob.setMode(switch (phone.state) {
      CallState.incoming => KnobMode.ring,
      CallState.dialing || CallState.active => KnobMode.call,
      CallState.idle => KnobMode.media,
    });
  }

  void _setFunction(KnobFunction f) {
    _back?.cancel();
    if (f != KnobFunction.volume) {
      _back = Timer(KnobControl.backToVolume, () {
        if (mounted) _setFunction(KnobFunction.volume);
      });
    }
    if (f == _function) return;
    setState(() => _function = f);
    _updateKnob();
  }

  void _flash({bool mute = false}) {
    _showMute = mute;
    _hide?.cancel();
    _hide = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _show = false);
    });
    setState(() => _show = true);
  }

  void _onEvent(KnobEvent e) {
    final hmi = Hmi.of(context);
    final media = hmi.media, phone = hmi.phone, app = hmi.app;
    final inCall = phone.state != CallState.idle;
    switch (e.action) {
      case KnobAction.turn:
        if (inCall) {
          hmi.volumes.userAdjusted();
          phone.stepCallVolume(e.steps);
        } else {
          switch (_function) {
            case KnobFunction.volume:
              hmi.volumes.userAdjusted();
              if (app.musicMuted) app.update((s) => s.musicMuted = false); // turning unmutes
              if (media.hasVolume) {
                media.setVolume((media.volume + e.steps * KnobControl.step).clamp(0.0, 1.0));
              }
            case KnobFunction.eq:
              app.update((s) => s.eqPreset = (s.eqPreset + e.steps).clamp(0, eqPresets.length - 1));
            case KnobFunction.balance:
              app.update((s) {
                final b = (s.balance + e.steps * KnobControl.balanceStep).clamp(-1.0, 1.0);
                s.balance = (b / KnobControl.balanceStep).round() * KnobControl.balanceStep;
              });
            case KnobFunction.screenBrightness:
              app.update((s) => s.brightness = _stepLevel(s.brightness, e.steps));
            case KnobFunction.knobBrightness:
              app.update((s) => s.knobBrightness = _stepLevel(s.knobBrightness, e.steps));
          }
          _setFunction(_function); // still in use: restart the way back to volume
        }
        _flash();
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
        if (inCall) phone.hangUp();
      case KnobAction.swipeUp || KnobAction.swipeDown:
        if (phone.state == CallState.incoming && e.action == KnobAction.swipeDown) {
          phone.hangUp(); // decline, like swiping a call away on a phone
          return;
        }
        if (inCall) return;
        const all = KnobFunction.values;
        final d = e.action == KnobAction.swipeUp ? 1 : all.length - 1;
        _setFunction(all[(_function.index + d) % all.length]);
        _flash();
      case KnobAction.swipeLeft || KnobAction.swipeRight:
        if (inCall) return;
        // Right = next track, left = previous (like the track buttons: |◀ ▶|).
        e.action == KnobAction.swipeRight ? media.next() : media.previous();
      case KnobAction.tap:
        if (phone.state == CallState.incoming) return;
        if (inCall) {
          phone.toggleMute();
        } else {
          app.update((s) => s.musicMuted = !s.musicMuted);
          _setFunction(KnobFunction.volume);
        }
        _flash(mute: true);
    }
  }

  static double _stepLevel(double v, int steps) {
    final x = (v + steps * KnobControl.balanceStep).clamp(0.1, 1.0);
    return (x / KnobControl.balanceStep).round() * KnobControl.balanceStep;
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    _back?.cancel();
    _watching?.removeListener(_updateKnob);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final media = hmi.media, phone = hmi.phone, app = hmi.app;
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
              listenable: Listenable.merge([media, phone, app]),
              builder: (context, _) {
                final inCall = phone.state != CallState.idle;
                final function = inCall ? KnobFunction.volume : _function;
                final v = inCall ? phone.callVolume : (media.hasVolume ? media.volume : null);
                if (_showMute) {
                  final muted = inCall ? phone.muted : app.musicMuted;
                  return _box(
                    _textRow(
                      inCall
                          ? (muted ? Icons.mic_off_rounded : Icons.mic_rounded)
                          : (muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
                      inCall ? 'Microphone' : 'Music',
                      muted ? 'Muted' : 'On',
                    ),
                  );
                }
                return _box(switch (function) {
                  KnobFunction.volume => _volumeRow(inCall, v, accent, !inCall && app.musicMuted),
                  KnobFunction.eq => _textRow(Icons.graphic_eq_rounded, 'EQ', eqPresets[app.eqPreset].name),
                  KnobFunction.balance => _textRow(Icons.swap_horiz_rounded, 'Balance', balanceLabel(app.balance)),
                  KnobFunction.screenBrightness => _textRow(
                    Icons.brightness_6_rounded,
                    'Screen brightness',
                    '${(app.brightness * 100).round()}%',
                  ),
                  KnobFunction.knobBrightness => _textRow(
                    Icons.adjust_rounded,
                    'Knob brightness',
                    '${(app.knobBrightness * 100).round()}%',
                  ),
                });
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _box(Widget child) => Container(
    width: 380,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    decoration: BoxDecoration(
      color: HmiColors.surfaceHi,
      borderRadius: BorderRadius.circular(20),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 16)],
    ),
    child: child,
  );

  Widget _textRow(IconData icon, String label, String value) => Row(
    children: [
      Icon(icon, size: 30),
      const SizedBox(width: 14),
      Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      const Spacer(),
      Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
    ],
  );

  Widget _volumeRow(bool inCall, double? v, Color accent, bool muted) => Row(
    children: [
      Icon(
        inCall
            ? Icons.phone_in_talk_rounded
            : (muted || v == null || v == 0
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
              color: inCall ? HmiColors.ok : (muted ? HmiColors.textDim : accent),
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
  );
}
