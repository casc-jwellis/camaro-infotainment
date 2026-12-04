import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// 240° arc gauge with a digital readout in the middle.
class ArcGauge extends StatelessWidget {
  const ArcGauge({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.unit,
    this.decimals = 0,
    this.warnAbove,
    this.warnBelow,
    this.size = 150,
  });

  final double value;
  final double min;
  final double max;
  final String label;
  final String unit;
  final int decimals;
  final double? warnAbove;
  final double? warnBelow;
  final double size;

  bool get warning => (warnAbove != null && value > warnAbove!) || (warnBelow != null && value < warnBelow!);

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final color = warning ? HmiColors.danger : accent;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ArcPainter(
          fraction: ((value - min) / (max - min)).clamp(0.0, 1.0),
          color: color,
          warnFraction: warnAbove == null ? null : ((warnAbove! - min) / (max - min)).clamp(0.0, 1.0),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value.toStringAsFixed(decimals),
                style: TextStyle(
                  fontSize: size * 0.22,
                  fontWeight: FontWeight.w700,
                  color: warning ? HmiColors.danger : HmiColors.text,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                unit,
                style: TextStyle(fontSize: size * 0.09, color: HmiColors.textDim),
              ),
              SizedBox(height: size * 0.03),
              Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontSize: size * 0.08,
                  color: HmiColors.textDim,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.fraction, required this.color, this.warnFraction});

  final double fraction;
  final Color color;
  final double? warnFraction;

  static const _start = pi * 150 / 180; // 240° sweep, opening at the bottom
  static const _sweep = pi * 240 / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.07;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final track = Paint()
      ..color = HmiColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, track);
    if (warnFraction != null) {
      final warn = Paint()
        ..color = HmiColors.danger.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke;
      canvas.drawArc(rect, _start + _sweep * warnFraction!, _sweep * (1 - warnFraction!), false, warn);
    }
    if (fraction > 0) {
      final value = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, _start, _sweep * fraction, false, value);
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.fraction != fraction || old.color != color || old.warnFraction != warnFraction;
}
