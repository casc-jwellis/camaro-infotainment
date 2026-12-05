import 'dart:async';

import 'package:flutter/foundation.dart';

enum CallState { idle, incoming, dialing, active }

enum CallDirection { incoming, outgoing, missed }

class Contact {
  const Contact(this.name, this.number, {this.label});
  final String name;
  final String number;

  /// Kind of number ("Mobile", "Home", "Work"), if known.
  final String? label;
}

class RecentCall {
  const RecentCall(this.contact, this.when, this.direction);
  final Contact contact;
  final DateTime when;
  final CallDirection direction;
}

/// One row per person: their latest call and how many calls they have in the list.
typedef RecentCaller = ({RecentCall last, int count});

/// Collapses call history (newest first) into recent callers, newest first. Calls are matched
/// by the phone number's last 10 digits, so "+1 555..." and "555..." are the same person;
/// calls with no number are matched by name.
List<RecentCaller> recentCallers(List<RecentCall> calls) {
  final order = <String>[];
  final last = <String, RecentCall>{};
  final count = <String, int>{};
  for (final c in calls) {
    final digits = c.contact.number.replaceAll(RegExp(r'\D'), '');
    final key = digits.isEmpty
        ? 'name:${c.contact.name}'
        : digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    if (!last.containsKey(key)) {
      order.add(key);
      last[key] = c;
    } else if (c.when.isAfter(last[key]!.when)) {
      last[key] = c;
    }
    count[key] = (count[key] ?? 0) + 1;
  }
  final rows = [for (final k in order) (last: last[k]!, count: count[k]!)];
  rows.sort((a, b) => b.last.when.compareTo(a.last.when));
  return rows;
}

/// Hands-free calling over Bluetooth HFP: PipeWire telephony on Raspberry Pi OS, oFono on AGL
/// (both over D-Bus). Contacts and call history from the phone over PBAP.
abstract class PhoneService extends ChangeNotifier {
  /// Calling is available.
  bool get connected;

  /// A phone is connected over Bluetooth (for music at least).
  bool get linked => connected;
  String get deviceName;
  double? get battery; // 0..1, null if the phone doesn't report it
  int? get signal; // 0..4, null if unknown
  CallState get state;
  Contact? get other;
  DateTime? get callStarted;
  bool get muted;
  bool get showCallScreen;
  List<RecentCall> get recents;
  List<Contact> get favorites;

  /// Every contact number on the phone, sorted by name.
  List<Contact> get contacts => const [];

  /// Why [contacts] is empty (loading, no access), shown on the Contacts tab.
  String? get contactsStatus => null;

  /// Why calling isn't available although a phone may be connected (shown on the Phone page).
  String? get unavailableReason => null;

  /// Call (speaker) volume 0..1 while a phone is connected for calls; null if unknown.
  double? get callVolume => null;

  /// Sets the call volume (the hands-free link has 16 levels, so it moves in steps of 1/15).
  void setCallVolume(double v) {}

  /// Turns the call volume up (+) or down (-) by knob clicks, 1/15 each.
  void stepCallVolume(int clicks) {
    final v = callVolume;
    if (v != null) setCallVolume((v + clicks / 15).clamp(0.0, 1.0));
  }

  void dial(Contact c);
  void answer();
  void hangUp();
  void toggleMute();
  void setShowCallScreen(bool show);
  void sendDtmf(String digit);

  /// Bench/dev only.
  void simulateIncoming();
}

class MockPhoneService extends PhoneService {
  static const _contacts = [
    Contact('Home', '(555) 010-1967'),
    Contact('Garage', '(555) 010-0350'),
    Contact('Paint Shop', '(555) 010-2244'),
    Contact('Parts Store', '(555) 010-6260'),
    Contact('Mom', '(555) 010-4411'),
  ];

  @override
  final bool connected = true;
  @override
  final String deviceName = 'Pixel 9 Pro';
  @override
  double battery = 0.78;
  @override
  int signal = 3;
  @override
  CallState state = CallState.idle;
  @override
  Contact? other;
  @override
  DateTime? callStarted;
  @override
  bool muted = false;
  @override
  bool showCallScreen = false;
  @override
  late final List<RecentCall> recents = [
    RecentCall(_contacts[1], DateTime.now().subtract(const Duration(minutes: 25)), CallDirection.outgoing),
    RecentCall(_contacts[3], DateTime.now().subtract(const Duration(hours: 3)), CallDirection.incoming),
    RecentCall(_contacts[2], DateTime.now().subtract(const Duration(hours: 5)), CallDirection.missed),
    RecentCall(_contacts[0], DateTime.now().subtract(const Duration(days: 1)), CallDirection.incoming),
    RecentCall(_contacts[4], DateTime.now().subtract(const Duration(days: 2)), CallDirection.outgoing),
  ];
  @override
  List<Contact> get favorites => _contacts;
  @override
  List<Contact> get contacts => [..._contacts]..sort((a, b) => a.name.compareTo(b.name));

  Timer? _connectTimer;
  bool _incoming = false;

  @override
  void dial(Contact c) {
    if (state != CallState.idle) return;
    other = c;
    _incoming = false;
    state = CallState.dialing;
    showCallScreen = true;
    muted = false;
    notifyListeners();
    _connectTimer = Timer(const Duration(seconds: 3), () {
      if (state != CallState.dialing) return;
      state = CallState.active;
      callStarted = DateTime.now();
      notifyListeners();
    });
  }

  @override
  void answer() {
    if (state != CallState.incoming) return;
    state = CallState.active;
    callStarted = DateTime.now();
    notifyListeners();
  }

  @override
  void hangUp() {
    if (state == CallState.idle) return;
    final dir = state == CallState.incoming
        ? CallDirection.missed
        : (_incoming ? CallDirection.incoming : CallDirection.outgoing);
    if (other != null) recents.insert(0, RecentCall(other!, DateTime.now(), dir));
    _connectTimer?.cancel();
    state = CallState.idle;
    other = null;
    callStarted = null;
    showCallScreen = false;
    notifyListeners();
  }

  @override
  double? callVolume = 0.6;

  @override
  void setCallVolume(double v) {
    callVolume = (v.clamp(0.0, 1.0) * 15).round() / 15;
    notifyListeners();
  }

  @override
  void toggleMute() {
    muted = !muted;
    notifyListeners();
  }

  @override
  void setShowCallScreen(bool show) {
    showCallScreen = show;
    notifyListeners();
  }

  @override
  void sendDtmf(String digit) {}

  @override
  void simulateIncoming() {
    if (state != CallState.idle) return;
    other = _contacts[1];
    _incoming = true;
    muted = false;
    state = CallState.incoming;
    showCallScreen = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectTimer?.cancel();
    super.dispose();
  }
}
