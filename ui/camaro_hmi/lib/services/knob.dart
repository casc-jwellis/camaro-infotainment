import 'dart:async';

/// What the knob did. Turns arrive one per click; the app adds them up.
enum KnobAction { turn, press, hold, swipeUp, swipeDown, swipeLeft, swipeRight, tap }

class KnobEvent {
  const KnobEvent(this.action, [this.steps = 0]);
  final KnobAction action;

  /// For turns: +1 per click clockwise, -1 counter-clockwise.
  final int steps;

  /// Parses a line from the knob firmware ("turn +1", "turn -1", "press", "hold",
  /// "swipe up|down|left|right" and "tap" on its touch screen).
  static KnobEvent? parse(String line) {
    final l = line.trim();
    if (l == 'press') return const KnobEvent(KnobAction.press);
    if (l == 'hold') return const KnobEvent(KnobAction.hold);
    switch (l) {
      case 'swipe up':
        return const KnobEvent(KnobAction.swipeUp);
      case 'swipe down':
        return const KnobEvent(KnobAction.swipeDown);
      case 'swipe left':
        return const KnobEvent(KnobAction.swipeLeft);
      case 'swipe right':
        return const KnobEvent(KnobAction.swipeRight);
      case 'tap':
        return const KnobEvent(KnobAction.tap);
    }
    if (l.startsWith('turn ')) {
      final n = int.tryParse(l.substring(5).replaceFirst('+', ''));
      if (n != null && n != 0) return KnobEvent(KnobAction.turn, n);
    }
    return null;
  }

  @override
  String toString() => action == KnobAction.turn ? 'turn $steps' : action.name;
}

/// What the knob's screen shows: what a press will do.
enum KnobMode {
  /// Speaker: turn = music volume, press = play/pause.
  media,

  /// Green phone: press = answer.
  ring,

  /// Red phone: press = hang up.
  call,
}

/// The control knob (T-Encoder-Pro, firmware in knob/).
abstract class KnobService {
  Stream<KnobEvent> get events;

  /// Tells the knob what to show (all three are sent again whenever it reconnects).
  void setMode(KnobMode mode);

  /// The volume the knob controls right now (0..1), shown as an arc; null = none.
  void setVolume(double? volume);

  /// The app's accent color (0xRRGGBB), for the knob's volume arc.
  void setAccent(int rgb);

  /// What a turn adjusts outside calls, as the knob draws it: `volume`,
  /// `eq PRESET COUNT GAIN,GAIN,GAIN,GAIN,GAIN NAME`, `balance -100..100`, `brightness 0..100`
  /// (the Pi's screen) or `knob 0..100` (the knob's own screen).
  void setPage(String page);

  /// Music muted (media) / microphone muted (in a call), shown on the knob.
  void setMuted(bool muted);

  /// The knob screen's brightness (0.1..1).
  void setBrightness(double brightness);

  /// Whether the knob ticks on its buzzer for swipes and taps.
  void setClick(bool on);
  void dispose();
}

/// No knob (web, tests).
class NoKnob implements KnobService {
  @override
  Stream<KnobEvent> get events => const Stream.empty();
  @override
  void setMode(KnobMode mode) {}
  @override
  void setVolume(double? volume) {}
  @override
  void setAccent(int rgb) {}
  @override
  void setPage(String page) {}
  @override
  void setMuted(bool muted) {}
  @override
  void setBrightness(double brightness) {}
  @override
  void setClick(bool on) {}
  @override
  void dispose() {}
}

/// A knob driven from code (tests, bench).
class FakeKnob implements KnobService {
  final _events = StreamController<KnobEvent>.broadcast();
  void emit(KnobEvent e) => _events.add(e);

  /// The last mode the app set.
  KnobMode? mode;
  @override
  void setMode(KnobMode mode) => this.mode = mode;

  double? volume;
  @override
  void setVolume(double? volume) => this.volume = volume;

  int? accent;
  @override
  void setAccent(int rgb) => accent = rgb;

  String page = 'volume';
  @override
  void setPage(String page) => this.page = page;

  bool muted = false;
  @override
  void setMuted(bool muted) => this.muted = muted;

  double? brightness;
  @override
  void setBrightness(double brightness) => this.brightness = brightness;

  bool? click;
  @override
  void setClick(bool on) => click = on;
  @override
  Stream<KnobEvent> get events => _events.stream;
  @override
  void dispose() => _events.close();
}
