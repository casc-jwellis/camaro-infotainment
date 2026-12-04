import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../services/hmi.dart';
import '../services/phone.dart';
import '../theme.dart';
import 'clock.dart';
import 'common.dart';

class StatusBar extends StatelessWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
        child: ListenableBuilder(
          listenable: Listenable.merge([hmi.app, hmi.phone]),
          builder: (context, _) {
            final phone = hmi.phone;
            final onHome = hmi.app.page == HmiPage.home; // Home has its own big clock
            return Row(
              children: [
                if (!onHome)
                  ClockBuilder(
                    builder: (context, now) => Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          fmtTime(now, use24h: hmi.app.use24h),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                        ),
                        if (!hmi.app.use24h) ...[
                          const SizedBox(width: 4),
                          Text(amPm(now), style: const TextStyle(fontSize: 13, color: HmiColors.textDim)),
                        ],
                      ],
                    ),
                  ),
                const Spacer(),
                if (phone.state != CallState.idle && !phone.showCallScreen) const _CallPill(),
                const Spacer(),
                if (phone.connected) ...[
                  const Icon(Icons.bluetooth_connected, size: 22, color: HmiColors.textDim),
                  const SizedBox(width: 6),
                  Text(phone.deviceName, style: const TextStyle(fontSize: 15, color: HmiColors.textDim)),
                  if (phone.signal != null) ...[const SizedBox(width: 16), _SignalBars(level: phone.signal!)],
                  if (phone.battery != null) ...[
                    const SizedBox(width: 16),
                    Icon(_batteryIcon(phone.battery!), size: 22, color: HmiColors.textDim),
                    Text(
                      '${(phone.battery! * 100).round()}%',
                      style: const TextStyle(fontSize: 15, color: HmiColors.textDim),
                    ),
                  ],
                ] else
                  const Row(
                    children: [
                      Icon(Icons.bluetooth_disabled, size: 22, color: HmiColors.textDim),
                      SizedBox(width: 6),
                      Text('No phone', style: TextStyle(fontSize: 15, color: HmiColors.textDim)),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  static IconData _batteryIcon(double b) {
    if (b > 0.9) return Icons.battery_full;
    if (b > 0.7) return Icons.battery_5_bar;
    if (b > 0.5) return Icons.battery_4_bar;
    if (b > 0.3) return Icons.battery_3_bar;
    if (b > 0.15) return Icons.battery_2_bar;
    return Icons.battery_alert;
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.level});
  final int level;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      for (var i = 0; i < 4; i++)
        Container(
          width: 5,
          height: 6.0 + i * 4,
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            color: i < level ? HmiColors.textDim : HmiColors.outline,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
    ],
  );
}

/// Shown in the status bar while a call is running with the call screen minimised.
class _CallPill extends StatelessWidget {
  const _CallPill();

  @override
  Widget build(BuildContext context) {
    final phone = Hmi.of(context).phone;
    return Material(
      color: HmiColors.ok,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => phone.setShowCallScreen(true),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ClockBuilder(
            builder: (context, now) => Row(
              children: [
                const Icon(Icons.phone_in_talk, size: 20, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  '${phone.other?.name ?? 'Call'}  '
                  '${phone.callStarted == null ? 'Calling…' : fmtDuration(now.difference(phone.callStarted!))}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
