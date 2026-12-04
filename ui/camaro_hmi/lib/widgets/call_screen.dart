import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../services/phone.dart';
import '../theme.dart';
import 'clock.dart';
import 'common.dart';

/// Full-screen incoming/active call view.
class CallScreen extends StatelessWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final phone = Hmi.of(context).phone;
    // Redraw on every phone change (mute, answered, caller name), not only when the shell rebuilds.
    return ListenableBuilder(listenable: phone, builder: (context, _) => _build(context, phone));
  }

  Widget _build(BuildContext context, PhoneService phone) {
    final accent = Theme.of(context).colorScheme.primary;
    final name = phone.other?.name ?? 'Unknown';
    return Material(
      color: HmiColors.bg,
      child: Stack(
        children: [
          if (phone.state != CallState.incoming)
            Positioned(
              top: 16,
              right: 16,
              child: RoundButton(
                icon: Icons.close_fullscreen_rounded,
                size: 64,
                tooltip: 'Minimise',
                onTap: () => phone.setShowCallScreen(false),
              ),
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 64,
                  backgroundColor: accent.withValues(alpha: 0.25),
                  child: Text(
                    name.characters.first,
                    style: TextStyle(fontSize: 56, color: accent, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 20),
                Text(name, style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(phone.other?.number ?? '', style: const TextStyle(fontSize: 20, color: HmiColors.textDim)),
                const SizedBox(height: 10),
                ClockBuilder(
                  builder: (context, now) => Text(switch (phone.state) {
                    CallState.incoming => 'Incoming call',
                    CallState.dialing => 'Calling…',
                    CallState.active =>
                      phone.callStarted == null ? 'Connected' : fmtDuration(now.difference(phone.callStarted!)),
                    CallState.idle => '',
                  }, style: TextStyle(fontSize: 22, color: accent, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 40),
                if (phone.state == CallState.incoming)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RoundButton(
                        icon: Icons.call_end_rounded,
                        size: 96,
                        color: HmiColors.danger,
                        foreground: Colors.white,
                        tooltip: 'Decline',
                        onTap: phone.hangUp,
                      ),
                      const SizedBox(width: 96),
                      RoundButton(
                        icon: Icons.call_rounded,
                        size: 96,
                        color: HmiColors.ok,
                        foreground: Colors.white,
                        tooltip: 'Answer',
                        onTap: phone.answer,
                      ),
                    ],
                  )
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RoundButton(
                        icon: phone.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                        size: 80,
                        color: phone.muted ? accent : null,
                        foreground: phone.muted ? Theme.of(context).colorScheme.onPrimary : null,
                        tooltip: phone.muted ? 'Unmute' : 'Mute',
                        onTap: phone.toggleMute,
                      ),
                      const SizedBox(width: 40),
                      RoundButton(
                        icon: Icons.call_end_rounded,
                        size: 96,
                        color: HmiColors.danger,
                        foreground: Colors.white,
                        tooltip: 'Hang up',
                        onTap: phone.hangUp,
                      ),
                      const SizedBox(width: 40),
                      RoundButton(
                        icon: Icons.dialpad_rounded,
                        size: 80,
                        tooltip: 'Keypad',
                        onTap: () {
                          phone.setShowCallScreen(false);
                        },
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
