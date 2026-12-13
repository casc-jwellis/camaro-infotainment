import 'package:flutter/material.dart';

import '../platform/platform.dart' as platform;
import '../services/audio.dart';
import '../services/hmi.dart';
import '../services/phone.dart';
import '../theme.dart';
import '../widgets/common.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final app = hmi.app;
    return ListenableBuilder(
      listenable: Listenable.merge([app, hmi.vehicle, hmi.phone, hmi.nav]),
      builder: (context, _) => Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Panel(
              padding: const EdgeInsets.all(20),
              child: ListView(
                children: [
                  const SectionTitle('Accent color · 1967 paint'),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final p in paintColors)
                        _Swatch(paint: p, selected: app.accent == p, onTap: () => app.update((s) => s.accent = p)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(app.accent.name, style: const TextStyle(fontSize: 16, color: HmiColors.textDim)),
                  const SizedBox(height: 20),
                  const SectionTitle('Display'),
                  _SliderRow(
                    icon: Icons.brightness_6_rounded,
                    label: 'Screen',
                    value: app.brightness,
                    min: 0.1,
                    onChanged: (v) => app.update((s) => s.brightness = v),
                  ),
                  _SliderRow(
                    icon: Icons.adjust_rounded,
                    label: 'Knob',
                    value: app.knobBrightness,
                    min: 0.1,
                    onChanged: (v) => app.update((s) => s.knobBrightness = v),
                  ),
                  _SwitchRow(
                    label: 'Knob touch click',
                    value: app.knobClick,
                    onChanged: (v) => app.update((s) => s.knobClick = v),
                  ),
                  _SwitchRow(
                    label: '24-hour clock',
                    value: app.use24h,
                    onChanged: (v) => app.update((s) => s.use24h = v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Panel(
              padding: const EdgeInsets.all(20),
              child: ListView(
                children: [
                  const SectionTitle('Audio'),
                  _SliderRow(
                    icon: Icons.swap_horiz_rounded,
                    label: 'Balance',
                    value: app.balance,
                    min: -1,
                    max: 1,
                    display: balanceLabel(app.balance),
                    onChanged: (v) => app.update((s) => s.balance = v),
                  ),
                  _SliderRow(
                    icon: Icons.swap_vert_rounded,
                    label: 'Fade',
                    value: app.fade,
                    min: -1,
                    max: 1,
                    display: 'n/a',
                    // Front and rear get the same signal from a stereo sound card.
                    onChanged: null,
                  ),
                  const Padding(
                    padding: EdgeInsets.only(left: 38, bottom: 8),
                    child: Text(
                      'Fade needs a sound card with separate front and rear outputs',
                      style: TextStyle(fontSize: 14, color: HmiColors.textDim),
                    ),
                  ),
                  const Row(
                    children: [
                      Icon(Icons.graphic_eq_rounded, color: HmiColors.textDim, size: 26),
                      SizedBox(width: 12),
                      Text('EQ', style: TextStyle(fontSize: 17)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < eqPresets.length; i++)
                        ChoiceChip(
                          label: Text(eqPresets[i].name, style: const TextStyle(fontSize: 16)),
                          selected: app.eqPreset == i,
                          onSelected: (_) => app.update((s) => s.eqPreset = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const SectionTitle('Bluetooth'),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.smartphone_rounded),
                    title: Text(hmi.phone.deviceName, style: const TextStyle(fontSize: 18)),
                    subtitle: Text(
                      hmi.phone.connected
                          ? 'Connected · calls, music'
                          : (hmi.phone.linked ? 'Connected · music (calls unavailable)' : 'Not connected'),
                    ),
                    trailing: OutlinedButton(onPressed: () {}, child: const Text('Pair new')),
                  ),
                  const SizedBox(height: 16),
                  const SectionTitle('Bench testing'),
                  _SwitchRow(
                    label: 'Simulate reverse gear',
                    value: hmi.vehicle.reverse,
                    onChanged: hmi.vehicle.simulateReverse,
                  ),
                  _SwitchRow(
                    label: 'Demo drive: Go drives the route without a GPS',
                    value: hmi.nav.simulate,
                    onChanged: (on) => hmi.nav.simulate = on,
                  ),
                  const SizedBox(height: 8),
                  if (hmi.phone is MockPhoneService)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: hmi.phone.simulateIncoming,
                        icon: const Icon(Icons.ring_volume_rounded),
                        label: const Text('Simulate incoming call'),
                      ),
                    ),
                  if (platform.canExit) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: platform.exitApp,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Exit to desktop'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  const Text(
                    'Camaro HMI 0.5 · Bluetooth music, calls, contacts and camera live, other data simulated',
                    style: TextStyle(fontSize: 13, color: HmiColors.textDim),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.paint, required this.selected, required this.onTap});
  final PaintColor paint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: paint.name,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: paint.color,
          shape: BoxShape.circle,
          border: Border.all(color: selected ? HmiColors.text : Colors.transparent, width: 3),
        ),
        child: selected
            ? Icon(Icons.check_rounded, color: paint.color.computeLuminance() > 0.45 ? Colors.black : Colors.white)
            : null,
      ),
    ),
  );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.display,
  });

  final IconData icon;
  final String label;
  final double value;
  final double min;
  final double max;
  final String? display;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Row(
      children: [
        Icon(icon, color: HmiColors.textDim, size: 26),
        const SizedBox(width: 12),
        SizedBox(width: 92, child: Text(label, style: const TextStyle(fontSize: 17))),
        Expanded(
          child: SliderTheme(
            // Centered controls (balance, fade, EQ) shouldn't look "filled" from the left.
            data: min < 0
                ? SliderTheme.of(context).copyWith(activeTrackColor: HmiColors.outline)
                : SliderTheme.of(context),
            child: Slider(value: value, min: min, max: max, onChanged: onChanged),
          ),
        ),
        SizedBox(
          width: 82,
          child: Text(
            display ?? '${(value * 100).round()}%',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 15, color: HmiColors.textDim),
          ),
        ),
      ],
    ),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
        Switch(value: value, onChanged: onChanged),
      ],
    ),
  );
}
