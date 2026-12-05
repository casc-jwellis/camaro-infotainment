import 'package:camaro_hmi/services/phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Recents collapse to one row per caller, newest first, with a count', () {
    final now = DateTime(2026, 12, 5, 12);
    RecentCall call(String name, String number, int minsAgo, CallDirection d) =>
        RecentCall(Contact(name, number), now.subtract(Duration(minutes: minsAgo)), d);
    final rows = recentCallers([
      call('Mom', '+1 (555) 010-2244', 5, CallDirection.missed),
      call('Garage', '5550109999', 20, CallDirection.outgoing),
      call('Mom', '5550102244', 30, CallDirection.incoming),
      call('Mom', '555-010-2244', 90, CallDirection.outgoing),
      call('Unknown', '', 100, CallDirection.missed),
    ]);
    expect([for (final r in rows) r.last.contact.name], ['Mom', 'Garage', 'Unknown']);
    expect([for (final r in rows) r.count], [3, 1, 1]);
    expect(rows.first.last.direction, CallDirection.missed); // the latest call decides the icon
  });
}
