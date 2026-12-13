import 'package:flutter/material.dart';

import 'pages/camera.dart';
import 'pages/home.dart';
import 'pages/map.dart';
import 'pages/media.dart';
import 'pages/phone.dart';
import 'pages/settings.dart';
import 'pages/vehicle.dart';
import 'services/app_state.dart';
import 'services/hmi.dart';
import 'services/phone.dart';
import 'widgets/call_screen.dart';
import 'widgets/knob_control.dart';
import 'widgets/nav_rail.dart';
import 'widgets/status_bar.dart';

/// Nav rail + status bar + current page, with the reverse camera and call screen on top.
class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final hmi = Hmi.of(context);
    return Scaffold(
      body: Stack(
        children: [
          Row(
            children: [
              const NavRail(),
              Expanded(
                child: Column(
                  children: [
                    const StatusBar(),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 16, 16),
                        child: ListenableBuilder(
                          listenable: hmi.app,
                          builder: (context, _) => AnimatedSwitcher(
                            duration: const Duration(milliseconds: 180),
                            child: KeyedSubtree(
                              key: ValueKey(hmi.app.page),
                              child: switch (hmi.app.page) {
                                HmiPage.home => const HomePage(),
                                HmiPage.map => const MapPage(),
                                HmiPage.media => const MediaPage(),
                                HmiPage.phone => const PhonePage(),
                                HmiPage.vehicle => const VehiclePage(),
                                HmiPage.camera => const CameraPage(),
                                HmiPage.settings => const SettingsPage(),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Reverse gear takes over the whole screen; a call screen sits above everything else.
          ListenableBuilder(
            listenable: Listenable.merge([hmi.vehicle, hmi.phone]),
            builder: (context, _) => Stack(
              children: [
                if (hmi.vehicle.reverse) const Positioned.fill(child: ReverseView()),
                if (hmi.phone.state != CallState.idle && hmi.phone.showCallScreen)
                  const Positioned.fill(child: CallScreen()),
              ],
            ),
          ),
          // Control knob: volume bar pops up here, over everything.
          const KnobControl(),
        ],
      ),
    );
  }
}
