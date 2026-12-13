import 'package:camaro_hmi/app.dart';
import 'package:camaro_hmi/services/camera.dart';
import 'package:camaro_hmi/services/knob.dart';
import 'package:camaro_hmi/services/media.dart';
import 'package:camaro_hmi/services/phone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens every page and runs through a call and reverse gear at the 1024x600 design size.
/// Any layout overflow or exception fails the test.
void main() {
  testWidgets('all pages render at 1024x600', (tester) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      CamaroHmi(media: MockMediaService(), phone: MockPhoneService(), camera: NoCameraService(), knob: NoKnob()),
    );
    await tester.pump(const Duration(seconds: 1));

    for (final label in ['Map', 'Media', 'Phone', 'Vehicle', 'Camera', 'Settings', 'Home']) {
      await tester.tap(find.text(label).first);
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: 'page $label');
    }

    // Phone page lists.
    await tester.tap(find.text('Phone').first);
    await tester.pump(const Duration(milliseconds: 500));
    for (final tab in ['Favorites', 'Contacts', 'Recents']) {
      await tester.tap(find.text(tab));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Mom'), findsWidgets);
    // Search contacts with the letter keyboard.
    await tester.tap(find.text('Contacts'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Search contacts'), findsOneWidget);
    for (final l in ['P', 'A']) {
      await tester.tap(find.text(l));
      await tester.pump();
    }
    expect(find.text('Paint Shop'), findsOneWidget);
    expect(find.text('Garage'), findsNothing);
    await tester.tap(find.text('Z'));
    await tester.pump();
    expect(find.textContaining('No contacts match'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Garage'), findsOneWidget);

    // Media sources
    await tester.tap(find.text('Media').first);
    await tester.pump(const Duration(milliseconds: 500));
    for (final s in ['Library', 'Video', 'Phone']) {
      await tester.tap(find.text(s).last);
      await tester.pump(const Duration(milliseconds: 500));
    }

    // Outgoing call from the Home call-back button, then hang up from the call screen.
    await tester.tap(find.text('Home').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Call Garage')); // the most recent call
    await tester.pump(const Duration(seconds: 4));
    expect(find.byTooltip('Hang up'), findsOneWidget);
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget, reason: 'mute shows on the call screen');
    await tester.tap(find.byTooltip('Unmute'));
    await tester.pump();
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Minimise'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.textContaining('Garage  0:0'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byTooltip('Hang up'));
    await tester.pump(const Duration(milliseconds: 500));

    // Simulated reverse
    await tester.tap(find.text('Settings').first);
    await tester.pump(const Duration(milliseconds: 500));
    final label = find.text('Simulate reverse gear');
    await tester.scrollUntilVisible(label, 200, scrollable: find.byType(Scrollable).last);
    await tester.pump(const Duration(milliseconds: 500));
    final row = find.ancestor(of: label, matching: find.byType(Row)).first; // nearest
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('R'), findsOneWidget);
    await tester.tap(find.text('Exit simulated reverse'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('R'), findsNothing);

    // Dispose app so the mock timers stop.
    await tester.pumpWidget(const SizedBox());
  });
}
