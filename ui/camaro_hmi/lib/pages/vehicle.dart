import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/gauge.dart';

class VehiclePage extends StatelessWidget {
  const VehiclePage({super.key});

  @override
  Widget build(BuildContext context) {
    final v = Hmi.of(context).vehicle;
    return ListenableBuilder(
      listenable: v,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Panel(
              child: Column(
                children: [
                  Row(
                    children: [
                      const SectionTitle('L99 6.2L · 6L80'),
                      const Spacer(),
                      Icon(Icons.circle, size: 10, color: v.connected ? HmiColors.ok : HmiColors.danger),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(v.source, style: const TextStyle(fontSize: 13, color: HmiColors.textDim)),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ArcGauge(value: v.speedMph, min: 0, max: 120, label: 'Speed', unit: 'mph'),
                            ArcGauge(
                              value: v.rpm,
                              min: 0,
                              max: 6600,
                              label: 'Engine',
                              unit: 'rpm',
                              warnAbove: 6000,
                            ),
                            ArcGauge(
                              value: v.coolantF,
                              min: 100,
                              max: 260,
                              label: 'Coolant',
                              unit: '°F',
                              warnAbove: 230,
                            ),
                            ArcGauge(
                              value: v.oilPsi,
                              min: 0,
                              max: 80,
                              label: 'Oil',
                              unit: 'psi',
                              warnBelow: 10,
                            ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            ArcGauge(
                              value: v.transF,
                              min: 80,
                              max: 280,
                              label: 'Trans',
                              unit: '°F',
                              warnAbove: 230,
                            ),
                            ArcGauge(
                              value: v.batteryV,
                              min: 10,
                              max: 16,
                              label: 'Battery',
                              unit: 'V',
                              decimals: 1,
                              warnBelow: 12.2,
                              warnAbove: 15.2,
                            ),
                            ArcGauge(
                              value: v.intakeF,
                              min: 0,
                              max: 200,
                              label: 'Intake',
                              unit: '°F',
                              warnAbove: 150,
                            ),
                            _GearDisplay(gear: v.gear),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Icon(
                  v.troubleCodes.isEmpty ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                  color: v.troubleCodes.isEmpty ? HmiColors.ok : HmiColors.warn,
                  size: 30,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: v.troubleCodes.isEmpty
                      ? const Text('No trouble codes stored', style: TextStyle(fontSize: 18))
                      : Text(
                          v.troubleCodes.map((c) => '${c.code} ${c.description}').join('  ·  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GearDisplay extends StatelessWidget {
  const _GearDisplay({required this.gear});
  final String gear;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 150,
      height: 150,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            gear,
            style: TextStyle(fontSize: 72, fontWeight: FontWeight.w800, color: accent, height: 1),
          ),
          const SizedBox(height: 8),
          const Text(
            'GEAR',
            style: TextStyle(
              fontSize: 12,
              color: HmiColors.textDim,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
