import 'package:flutter/material.dart';

/// A 1967 Camaro paint color, used as the UI accent.
/// Hex values are on-screen approximations, lightened where needed for contrast on black.
class PaintColor {
  const PaintColor(this.name, this.color);
  final String name;
  final Color color;
}

const paintColors = <PaintColor>[
  PaintColor('Bolero Red', Color(0xFFD0343B)),
  PaintColor('Marina Blue', Color(0xFF3C82D0)),
  PaintColor('Butternut Yellow', Color(0xFFE9C46A)),
  PaintColor('Granada Gold', Color(0xFFC9A464)),
  PaintColor('Mountain Green', Color(0xFF5E9C72)),
  PaintColor('Nantucket Blue', Color(0xFF7FA6CF)),
  PaintColor('Royal Plum', Color(0xFFA8669A)),
  PaintColor('Ermine White', Color(0xFFEDEBE0)),
];

class HmiColors {
  static const bg = Color(0xFF0A0B0D);
  static const surface = Color(0xFF15171B);
  static const surfaceHi = Color(0xFF1E2127);
  static const outline = Color(0xFF2B2F37);
  static const text = Color(0xFFEDEEF0);
  static const textDim = Color(0xFF959BA6);
  static const ok = Color(0xFF4CB77D);
  static const warn = Color(0xFFE8A33A);
  static const danger = Color(0xFFE5484D);
}

/// Logical design size. The UI is laid out for a 1024x600 landscape screen and scaled to fit
/// whatever screen it runs on (see ScaledCanvas).
const designSize = Size(1024, 600);

ThemeData buildTheme(Color accent) {
  final onAccent = accent.computeLuminance() > 0.45 ? Colors.black : Colors.white;
  final scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: onAccent,
    secondary: accent,
    onSecondary: onAccent,
    surface: HmiColors.surface,
    onSurface: HmiColors.text,
    error: HmiColors.danger,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: Brightness.dark);
  return base.copyWith(
    scaffoldBackgroundColor: HmiColors.bg,
    focusColor: accent.withValues(alpha: 0.30),
    hoverColor: Colors.white.withValues(alpha: 0.04),
    splashFactory: InkRipple.splashFactory,
    iconTheme: const IconThemeData(color: HmiColors.text, size: 30),
    textTheme: base.textTheme.apply(bodyColor: HmiColors.text, displayColor: HmiColors.text),
    dividerColor: HmiColors.outline,
    sliderTheme: base.sliderTheme.copyWith(
      trackHeight: 8,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 26),
      activeTrackColor: accent,
      inactiveTrackColor: HmiColors.outline,
      thumbColor: accent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? onAccent : HmiColors.textDim,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? accent : HmiColors.outline,
      ),
    ),
  );
}
