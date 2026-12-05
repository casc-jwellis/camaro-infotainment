// Camaro knob firmware. The knob reports over its USB serial port (/dev/ttyACM0 on the Pi):
//   "turn +1" / "turn -1" per click, "press", "hold" (0.7 s). The Camaro HMI reads these:
//   turn = volume, press = play/pause / answer / hang up, hold = hang up.
// The app tells the knob what a press will do ("mode media", "mode ring", "mode call"), the
// volume ("vol 0".."vol 100", "vol -" for none) and its accent color ("accent RRGGBB"); the round
// screen shows them (screen.cpp), and what a turn adjusts ("show volume", "show eq ...",
// "show balance N", "show brightness N", "show knob N"), whether the music / microphone is
// muted ("muted on|off"), its own brightness ("bright 10..100"), and whether touches click on
// the buzzer ("click on|off"). Touches are reported as "swipe up|down|left|right" and "tap".
// Optional keyboard mode (KEYBOARD below): turn = Tab / Shift+Tab, press = Enter, hold = Escape.
#include <Arduino.h>
#include <USB.h>
#include <USBHIDKeyboard.h>

#include "pins.h"
#include "screen.h"
#include "touch.h"

// ---- Settings ----
static const char *VERSION = "camaro-knob 1.6";
static const bool KEYBOARD = false;           // also send keys (focus navigation) as a USB keyboard
static const bool REVERSE = false;            // turn direction backwards? flip this
static const bool HALF_STEP = true;           // this knob rests at both 00 and 11: a click is half a cycle
static const uint32_t HOLD_MS = 700;          // hold this long for Escape (Home)
static const uint32_t DEBOUNCE_MS = 25;
static const bool CLICK_SOUND = false;        // tick on the buzzer for each press / turn
static bool touchClick = true;                // tick for swipes and taps (no physical click); app: "click on|off"

USBHIDKeyboard Keyboard;

// ---- Rotary encoder (interrupt-driven quadrature decode) ----
// Each valid A/B transition is +1 / -1; a detent is counted when the encoder settles back at
// its rest position, so contact bounce and missed edges can't add up to extra clicks.
static volatile int32_t detents = 0;
static volatile int8_t partial = 0;
static volatile uint8_t lastAB = 0;

static void IRAM_ATTR onEncoder() {
  static const int8_t step[16] = {0, -1, 1, 0, 1, 0, 0, -1, -1, 0, 0, 1, 0, 1, -1, 0};
  const uint8_t ab = (digitalRead(KNOB_DATA_A) << 1) | digitalRead(KNOB_DATA_B);
  partial += step[(lastAB << 2) | ab];
  lastAB = ab;
  const bool rest = ab == 0b11 || (HALF_STEP && ab == 0b00);
  if (rest) {
    if (partial >= 2) detents++;
    else if (partial <= -2) detents--;
    partial = 0;
  }
}

// ---- Buzzer ----
static void tick(uint32_t hz = 4000, uint32_t ms = 4) {
  if (!CLICK_SOUND) return;
  ledcWriteTone(0, hz);
  delay(ms);
  ledcWriteTone(0, 0);
}

static void touchTick() {
  if (!touchClick) return;
  const uint32_t hz = 3500, ms = 8;
  ledcWriteTone(0, hz);
  delay(ms);
  ledcWriteTone(0, 0);
}

// ---- Key presses ----
static void sendTab(bool back) {
  if (!KEYBOARD) return;
  if (back) Keyboard.press(KEY_LEFT_SHIFT);
  Keyboard.press(KEY_TAB);
  delay(4);
  Keyboard.releaseAll();
}

static void sendKey(uint8_t key) {
  if (!KEYBOARD) return;
  Keyboard.press(key);
  delay(4);
  Keyboard.releaseAll();
}

// ---- Serial commands from the Pi ----
static String line;

static void handleLine(const String &cmd) {
  if (cmd == "ping") Serial.printf("pong %s\n", VERSION);
  else if (cmd == "version") Serial.println(VERSION);
  else if (cmd == "mode media") screenMode(ScreenMode::media);
  else if (cmd == "mode ring") screenMode(ScreenMode::ring);
  else if (cmd == "mode call") screenMode(ScreenMode::call);
  else if (cmd == "vol -") screenVolume(-1);
  else if (cmd.startsWith("vol ")) screenVolume(cmd.substring(4).toInt());
  else if (cmd.startsWith("accent ") && cmd.length() == 13) screenAccent(strtoul(cmd.c_str() + 7, nullptr, 16));
  else if (cmd.startsWith("show ")) screenShow(cmd.c_str() + 5);
  else if (cmd == "muted on") screenMuted(true);
  else if (cmd == "muted off") screenMuted(false);
  else if (cmd.startsWith("bright ")) screenBrightness(cmd.substring(7).toInt());
  else if (cmd == "click on") touchClick = true;
  else if (cmd == "click off") touchClick = false;
  // Anything else is ignored: a terminal that echoes our own output back must not start a loop.
}

void setup() {
  pinMode(KNOB_DATA_A, INPUT_PULLUP);
  pinMode(KNOB_DATA_B, INPUT_PULLUP);
  pinMode(KNOB_KEY, INPUT_PULLUP);
  lastAB = (digitalRead(KNOB_DATA_A) << 1) | digitalRead(KNOB_DATA_B);
  attachInterrupt(KNOB_DATA_A, onEncoder, CHANGE);
  attachInterrupt(KNOB_DATA_B, onEncoder, CHANGE);

  ledcSetup(0, 4000, 8);
  ledcAttachPin(BUZZER_DATA, 0);
  ledcWriteTone(0, 0);

  if (KEYBOARD) Keyboard.begin();
  Serial.begin(115200);
  USB.begin();
  screenBegin();
  touchBegin();
}

void loop() {
  static uint32_t pressedAt = 0;
  static bool down = false, held = false;
  static uint32_t lastChange = 0;

  // Turns: send one key per detent, in order.
  noInterrupts();
  const int32_t n = detents;
  detents = 0;
  interrupts();
  if (n != 0) screenWake();
  for (int32_t i = 0; i < abs(n); i++) {
    const bool right = (n > 0) != REVERSE;
    sendTab(!right);
    tick(3000, 2);
    Serial.println(right ? "turn +1" : "turn -1");
  }

  // Press: Enter on release, Escape once held long enough.
  const bool now = digitalRead(KNOB_KEY) == LOW;
  const uint32_t t = millis();
  if (now != down && t - lastChange > DEBOUNCE_MS) {
    lastChange = t;
    down = now;
    if (down) {
      screenWake();
      pressedAt = t;
      held = false;
      tick();
    } else if (!held) {
      sendKey(KEY_RETURN);
      Serial.println("press");
    }
  }
  if (down && !held && t - pressedAt >= HOLD_MS) {
    held = true;
    sendKey(KEY_ESC);
    tick(2000, 30);
    Serial.println("hold");
  }

  while (Serial.available()) {
    const char c = Serial.read();
    if (c == '\n' || c == '\r') {
      handleLine(line);
      line = "";
    } else if (line.length() < 200) {
      line += c;
    }
  }
  const Swipe s = touchLoop(down, n != 0);
  if (s != Swipe::none) {
    screenWake();
    touchTick();
    switch (s) {
      case Swipe::up: Serial.println("swipe up"); break;
      case Swipe::down: Serial.println("swipe down"); break;
      case Swipe::left: Serial.println("swipe left"); break;
      case Swipe::right: Serial.println("swipe right"); break;
      case Swipe::tap: Serial.println("tap"); break;
      default: break;
    }
  }

  screenLoop();
  delay(2);
}
