import 'package:flutter/material.dart';

import '../services/hmi.dart';
import '../services/vehicle.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Camera page (manual view). The same view goes full screen automatically in reverse.
class CameraPage extends StatelessWidget {
  const CameraPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = Hmi.of(context).app;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: CameraFeed(guideLines: app.guideLines),
            ),
          ),
          const SizedBox(height: 12),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: HmiColors.textDim),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Switches to this view automatically in reverse',
                    style: TextStyle(fontSize: 16, color: HmiColors.textDim),
                  ),
                ),
                const Text('Guide lines', style: TextStyle(fontSize: 18)),
                const SizedBox(width: 12),
                Switch(value: app.guideLines, onChanged: (v) => app.update((s) => s.guideLines = v)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen reverse view, shown over everything while the car is in reverse.
class ReverseView extends StatelessWidget {
  const ReverseView({super.key});

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    final app = hmi.app;
    return Material(
      color: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(child: CameraFeed(guideLines: app.guideLines)),
          // Bench only: the mock has no gear lever, so give a way out of the simulated reverse view.
          if (hmi.vehicle is MockVehicleService)
            Positioned(
              top: 16,
              right: 16,
              child: OutlinedButton(
                onPressed: () => hmi.vehicle.simulateReverse(false),
                child: const Text('Exit simulated reverse'),
              ),
            ),
          Positioned(
            top: 16,
            left: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: HmiColors.warn, borderRadius: BorderRadius.circular(10)),
              child: const Text(
                'R',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder for the UVC camera stream (GStreamer in the AGL build), with parking guide lines.
class CameraFeed extends StatelessWidget {
  const CameraFeed({super.key, required this.guideLines});
  final bool guideLines;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B2230), Color(0xFF2A2B2E), Color(0xFF3A3833)],
        ),
      ),
      child: Stack(
        children: [
          if (guideLines) const Positioned.fill(child: CustomPaint(painter: _GuideLinesPainter())),
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.videocam_off_rounded, size: 48, color: HmiColors.textDim),
                SizedBox(height: 8),
                Text('Camera not connected', style: TextStyle(fontSize: 20, color: HmiColors.textDim)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideLinesPainter extends CustomPainter {
  const _GuideLinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Two converging side lines with distance markers: red (close), yellow, green (far).
    final w = size.width, h = size.height;
    double xAt(double t, bool left) {
      // t: 0 at bottom edge, 1 at the far end.
      final bottom = left ? w * 0.16 : w * 0.84;
      final top = left ? w * 0.36 : w * 0.64;
      return bottom + (top - bottom) * t;
    }

    double yAt(double t) => h * (1 - 0.62 * t);
    const bands = [
      (0.0, 0.25, Color(0xFFE5484D)),
      (0.25, 0.55, Color(0xFFE9C46A)),
      (0.55, 1.0, Color(0xFF4CB77D)),
    ];
    for (final (a, b, color) in bands) {
      final p = Paint()
        ..color = color
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      for (final left in [true, false]) {
        canvas.drawLine(Offset(xAt(a, left), yAt(a)), Offset(xAt(b, left), yAt(b)), p);
      }
      // Cross marker at the far end of each band.
      final markLen = (xAt(b, false) - xAt(b, true)) * 0.12;
      canvas.drawLine(Offset(xAt(b, true), yAt(b)), Offset(xAt(b, true) + markLen, yAt(b)), p);
      canvas.drawLine(Offset(xAt(b, false), yAt(b)), Offset(xAt(b, false) - markLen, yAt(b)), p);
    }
  }

  @override
  bool shouldRepaint(_GuideLinesPainter old) => false;
}
