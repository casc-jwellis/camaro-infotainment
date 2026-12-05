#include "touch.h"

#include <Arduino.h>
#include <Wire.h>

#include "pins.h"

// ---- Settings ----
static const uint8_t ROTATION = 0;          // match screen.cpp: 0-3, quarter turns clockwise
static const int16_t MIN_SWIPE = 70;        // pixels the finger must travel (screen is 390 across)
static const uint32_t MAX_SWIPE_MS = 1000;  // slower than this is not a swipe
static const int16_t MAX_TAP_MOVE = 25;     // a tap stays within this many pixels
static const uint32_t MAX_TAP_MS = 350;     // and is this quick
static const uint32_t POLL_MS = 15;

// Current boards: CST816 touch controller at 0x15 (with the CO5300 screen). Early boards have a
// CHSC5816 (0x2E), not supported yet.
static const uint8_t CST816 = 0x15, CHSC5816 = 0x2E;
static bool ok = false;

static bool present(uint8_t addr) {
  Wire.beginTransmission(addr);
  return Wire.endTransmission() == 0;
}

void touchBegin() {
  pinMode(TOUCH_RST, OUTPUT);
  digitalWrite(TOUCH_RST, LOW);
  delay(10);
  digitalWrite(TOUCH_RST, HIGH);
  delay(60);
  Wire.begin(IIC_SDA, IIC_SCL, 400000);
  if (present(CST816)) {
    ok = true;
    // Keep it awake (it otherwise sleeps between touches and misses the start of a swipe).
    Wire.beginTransmission(CST816);
    Wire.write(0xFE);
    Wire.write(0x01);
    Wire.endTransmission();
    Serial.println("touch: CST816");
  } else if (present(CHSC5816)) {
    Serial.println("touch: CHSC5816 (not supported yet)");
  } else {
    Serial.println("touch: none found");
  }
}

// One reading: finger down and where. False when not touched (or the chip is asleep).
static bool read(int16_t &x, int16_t &y) {
  Wire.beginTransmission(CST816);
  Wire.write(0x02);  // finger count, then X and Y
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(CST816, (uint8_t)5) != 5) return false;
  uint8_t b[5];
  for (auto &v : b) v = Wire.read();
  if ((b[0] & 0x0F) == 0) return false;
  int16_t rx = ((b[1] & 0x0F) << 8) | b[2], ry = ((b[3] & 0x0F) << 8) | b[4];
  switch (ROTATION) {
    case 1: x = SCREEN_WIDTH - 1 - ry; y = rx; break;
    case 2: x = SCREEN_WIDTH - 1 - rx; y = SCREEN_HEIGHT - 1 - ry; break;
    case 3: x = ry; y = SCREEN_HEIGHT - 1 - rx; break;
    default: x = rx; y = ry;
  }
  return true;
}

Swipe touchLoop(bool pressed, bool turned) {
  static uint32_t lastPoll = 0, startT = 0;
  static bool down = false, wasPressed = false, wasTurned = false;
  if (turned) wasTurned = true;
  static int16_t sx, sy, lx, ly;
  if (!ok) return Swipe::none;
  const uint32_t t = millis();
  if (t - lastPoll < POLL_MS) return Swipe::none;
  lastPoll = t;

  int16_t x, y;
  const bool touching = read(x, y);
  if (touching) {
    if (!down) {
      down = true;
      wasPressed = false;
      wasTurned = turned;
      startT = t;
      sx = lx = x;
      sy = ly = y;
    }
    lx = x;
    ly = y;
    if (pressed) wasPressed = true;
    return Swipe::none;
  }
  if (!down) return Swipe::none;
  down = false;  // finger lifted: was it a swipe?
  if (wasPressed || pressed || wasTurned || t - startT > MAX_SWIPE_MS) return Swipe::none;
  const int16_t dx = lx - sx, dy = ly - sy, moved = max(abs(dx), abs(dy));
  if (moved <= MAX_TAP_MOVE && t - startT <= MAX_TAP_MS) return Swipe::tap;
  if (moved < MIN_SWIPE) return Swipe::none;
  if (abs(dx) > abs(dy)) return dx > 0 ? Swipe::right : Swipe::left;
  return dy > 0 ? Swipe::down : Swipe::up;
}
