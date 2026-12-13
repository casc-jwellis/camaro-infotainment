import 'package:flutter/widgets.dart';

import 'app_state.dart';
import 'camera.dart';
import 'knob.dart';
import 'media.dart';
import 'navigation.dart';
import 'phone.dart';
import 'vehicle.dart';
import 'volume_memory.dart';

/// Gives every widget access to app state and the services.
class Hmi extends InheritedWidget {
  const Hmi({
    super.key,
    required this.app,
    required this.media,
    required this.phone,
    required this.vehicle,
    required this.camera,
    required this.knob,
    required this.volumes,
    required this.nav,
    required super.child,
  });

  final AppState app;
  final MediaService media;
  final PhoneService phone;
  final VehicleService vehicle;
  final CameraService camera;
  final KnobService knob;
  final VolumeMemory volumes;

  /// Directions (and the GPS: nav.gps).
  final NavService nav;

  static Hmi of(BuildContext context) {
    final hmi = context.dependOnInheritedWidgetOfExactType<Hmi>();
    assert(hmi != null, 'No Hmi above this widget');
    return hmi!;
  }

  @override
  bool updateShouldNotify(Hmi old) =>
      app != old.app ||
      media != old.media ||
      phone != old.phone ||
      vehicle != old.vehicle ||
      camera != old.camera ||
      knob != old.knob ||
      volumes != old.volumes ||
      nav != old.nav;
}
