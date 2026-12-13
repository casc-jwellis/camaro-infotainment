import 'gps.dart';
import 'navigation.dart';

GpsService createGps() => NoGps();

NavService createNavService(GpsService gps) => NavService(gps: gps);

/// The offline map file, if there is one.
String? mapFile() => null;
