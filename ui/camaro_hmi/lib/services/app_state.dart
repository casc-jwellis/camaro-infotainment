import 'package:flutter/foundation.dart';

import '../theme.dart';

enum HmiPage { home, media, phone, vehicle, camera, settings }

/// UI-level settings and navigation. Persistence comes later (AGL build).
class AppState extends ChangeNotifier {
  HmiPage page = HmiPage.home;
  PaintColor accent = paintColors.first;
  double brightness = 0.8;
  double balance = 0; // -1 left .. 1 right
  double fade = 0; // -1 rear .. 1 front
  int eqPreset = 0; // index into eqPresets (services/audio.dart)
  bool use24h = false;
  bool guideLines = true;
  bool cameraMirror = true; // like a real backup camera: the picture matches the mirrors

  void go(HmiPage p) {
    if (page == p) return;
    page = p;
    notifyListeners();
  }

  void update(void Function(AppState s) change) {
    change(this);
    notifyListeners();
  }
}
