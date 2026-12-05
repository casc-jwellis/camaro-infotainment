import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../services/hmi.dart';
import '../theme.dart';
import '../widgets/clock.dart';
import '../widgets/common.dart';
import '../widgets/gauge.dart';
import 'media.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 11,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
                child: ListenableBuilder(
                  listenable: hmi.app,
                  builder: (context, _) => ClockBuilder(
                    builder: (context, now) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Shrinks to fit for the widest times ("12:58 PM").
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                fmtTime(now, use24h: hmi.app.use24h),
                                style: const TextStyle(fontSize: 84, fontWeight: FontWeight.w300, height: 1.05),
                              ),
                              if (!hmi.app.use24h) ...[
                                const SizedBox(width: 8),
                                Text(amPm(now), style: const TextStyle(fontSize: 26, color: HmiColors.textDim)),
                              ],
                            ],
                          ),
                        ),
                        Text(fmtDate(now), style: const TextStyle(fontSize: 20, color: HmiColors.textDim)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Expanded(child: NowPlayingCard(compact: true)),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 9,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Panel(
                  onTap: () => hmi.app.go(HmiPage.vehicle),
                  child: ListenableBuilder(
                    listenable: hmi.vehicle,
                    builder: (context, _) {
                      final v = hmi.vehicle;
                      return Column(
                        children: [
                          Row(
                            children: [
                              const SectionTitle('Engine'),
                              const Spacer(),
                              _GearBadge(gear: v.gear),
                            ],
                          ),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                ArcGauge(value: v.speedMph, min: 0, max: 120, label: 'Speed', unit: 'mph', size: 160),
                                ArcGauge(
                                  value: v.rpm,
                                  min: 0,
                                  max: 6600,
                                  label: 'Engine',
                                  unit: 'rpm',
                                  warnAbove: 6000,
                                  size: 160,
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _MiniStat('Coolant', '${v.coolantF.round()}°F', warn: v.coolantF > 230),
                              _MiniStat('Oil', '${v.oilPsi.round()} psi', warn: v.oilPsi < 10),
                              _MiniStat('Battery', '${v.batteryV.toStringAsFixed(1)} V', warn: v.batteryV < 12.2),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 96,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListenableBuilder(
                        listenable: hmi.phone,
                        builder: (context, _) {
                          // Call back the most recent call (any direction, missed included), else the
                          // first favorite; without a phone, open the music.
                          final phone = hmi.phone;
                          final last = phone.recents.where((r) => r.contact.number.isNotEmpty).firstOrNull?.contact;
                          final who = phone.connected ? (last ?? phone.favorites.firstOrNull) : null;
                          return who == null
                              ? BigButton(
                                  icon: Icons.music_note_rounded,
                                  label: 'Media',
                                  onTap: () => hmi.app.go(HmiPage.media),
                                )
                              : BigButton(
                                  icon: Icons.phone_rounded,
                                  label: 'Call ${who.name}',
                                  onTap: () => phone.dial(who),
                                );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BigButton(
                        icon: Icons.dialpad_rounded,
                        label: 'Phone',
                        onTap: () => hmi.app.go(HmiPage.phone),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BigButton(
                        icon: Icons.videocam_rounded,
                        label: 'Camera',
                        onTap: () => hmi.app.go(HmiPage.camera),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GearBadge extends StatelessWidget {
  const _GearBadge({required this.gear});
  final String gear;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: accent, width: 2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        gear,
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: accent),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, {this.warn = false});
  final String label;
  final String value;
  final bool warn;

  @override
  Widget build(BuildContext context) => Expanded(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: warn ? HmiColors.danger : HmiColors.text,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              color: HmiColors.textDim,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    ),
  );
}
