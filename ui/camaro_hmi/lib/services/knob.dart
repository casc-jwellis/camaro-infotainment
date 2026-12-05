import 'dart:async';

/// What the knob did. Turns arrive one per click; the app adds them up.
enum KnobAction { turn, press, hold }

class KnobEvent {
  const KnobEvent(this.action, [this.steps = 0]);
  final KnobAction action;

  /// For turns: +1 per click clockwise, -1 counter-clockwise.
  final int steps;

  /// Parses a line from the knob firmware ("turn +1", "turn -1", "press", "hold").
  static KnobEvent? parse(String line) {
    final l = line.trim();
    if (l == 'press') return const KnobEvent(KnobAction.press);
    if (l == 'hold') return const KnobEvent(KnobAction.hold);
    if (l.startsWith('turn ')) {
      final n = int.tryParse(l.substring(5).replaceFirst('+', ''));
      if (n != null && n != 0) return KnobEvent(KnobAction.turn, n);
    }
    return null;
  }

  @override
  String toString() => action == KnobAction.turn ? 'turn $steps' : action.name;
}

/// The control knob (T-Encoder-Pro, firmware in knob/).
abstract class KnobService {
  Stream<KnobEvent> get events;
  void dispose();
}

/// No knob (web, tests).
class NoKnob implements KnobService {
  @override
  Stream<KnobEvent> get events => const Stream.empty();
  @override
  void dispose() {}
}

/// A knob driven from code (tests, bench).
class FakeKnob implements KnobService {
  final _events = StreamController<KnobEvent>.broadcast();
  void emit(KnobEvent e) => _events.add(e);
  @override
  Stream<KnobEvent> get events => _events.stream;
  @override
  void dispose() => _events.close();
}
