#include "screen.h"

#include <Arduino.h>
#include <Arduino_GFX_Library.h>
#include <math.h>

#include "FreeSansBold10pt7b.h"
#include "pins.h"

// ---- Settings ----
static const uint8_t ROTATION = 0;          // 0-3: turn the picture to match how the knob is mounted
static const uint8_t BRIGHT = 0xD0;         // normal brightness (0-255)
static const uint8_t DIM = 0x18;            // low glow when the knob hasn't been touched for a while
static const uint8_t CALL_DIM = 0x50;       // in a call, dimmed but still easy to see
static const uint32_t DIM_AFTER_MS = 10000;
static const uint32_t SHIFT_EVERY_MS = 60000;  // nudge the picture a few pixels (AMOLED burn-in)

// The T-Encoder-Pro's screen is a CO5300 (current boards) or SH8601 (early boards); both take
// the same commands for what we use. No touch: the knob only shows.
static Arduino_DataBus *bus = new Arduino_ESP32QSPI(SCREEN_CS, SCREEN_SCLK, SCREEN_SDIO0, SCREEN_SDIO1,
                                                    SCREEN_SDIO2, SCREEN_SDIO3);
static Arduino_CO5300 *panel = new Arduino_CO5300(bus, SCREEN_RST, 0, false, SCREEN_WIDTH, SCREEN_HEIGHT);
static Arduino_Canvas *gfx = nullptr;  // drawn off-screen (PSRAM), then sent in one go: no flicker
static bool ok = false;

static ScreenMode mode = ScreenMode::media;
static uint32_t lastUsed = 0, lastShift = 0;
static uint8_t shiftStep = 0;
static int16_t level = -1;  // brightness last sent

static uint16_t rgb(uint8_t r, uint8_t g, uint8_t b) { return ((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3); }
static const uint16_t C_WHITE = 0xFFFF;
static const uint16_t C_GREEN = rgb(36, 196, 84);
static const uint16_t C_RED = rgb(226, 48, 48);
static const uint16_t C_GREY = rgb(150, 150, 150);

static void brightness(uint8_t b) {
  if (b == level) return;
  level = b;
  panel->setBrightness(b);
}

// A thick arc with round ends (angles in degrees, 0 = right, 90 = down).
static void arc(float cx, float cy, float r, float t, float a0, float a1, uint16_t c) {
  const float step = max(0.5f, float((t / 5) / r * 180 / PI));
  for (float a = a0; a <= a1 + 0.01f; a += step) {
    const float rad = a * DEG_TO_RAD;
    gfx->fillCircle(cx + r * cosf(rad), cy + r * sinf(rad), t / 2, c);
  }
}

// A thick line with round ends.
static void stroke(float x0, float y0, float x1, float y1, float t, uint16_t c) {
  const float len = hypotf(x1 - x0, y1 - y0);
  const int n = max(1, int(len / (t / 5)));
  for (int i = 0; i <= n; i++) gfx->fillCircle(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, t / 2, c);
}

// A phone handset: a curved body bulging towards `dir` (degrees) with an ear and a mouth piece.
static void handset(float cx, float cy, float dir, uint16_t c) {
  const float R = 72, T = 32, span = 58;
  const float bx = cx - 0.72f * R * cosf(dir * DEG_TO_RAD), by = cy - 0.72f * R * sinf(dir * DEG_TO_RAD);
  arc(bx, by, R, T, dir - span, dir + span, c);
  for (int s = -1; s <= 1; s += 2) {
    const float a = (dir + s * span) * DEG_TO_RAD;
    const float ex = bx + R * cosf(a), ey = by + R * sinf(a);
    // The piece points back across the body, towards the middle.
    const float ix = ex + (bx - ex) * 0.28f, iy = ey + (by - ey) * 0.28f;
    stroke(ex, ey, ix, iy, T + 14, c);
  }
}

static void label(const char *text, int16_t cx, int16_t y, uint16_t c) {
  gfx->setFont(&FreeSansBold10pt7b);
  gfx->setTextSize(2);
  gfx->setTextColor(c);
  int16_t x1, y1;
  uint16_t w, h;
  gfx->getTextBounds(text, 0, 0, &x1, &y1, &w, &h);
  gfx->setCursor(cx - w / 2 - x1, y);
  gfx->print(text);
}

static void draw() {
  if (!ok) return;
  static const int8_t shifts[][2] = {{0, 0}, {4, 0}, {4, 4}, {0, 4}, {-4, 4}, {-4, 0}, {-4, -4}, {0, -4}, {4, -4}};
  const int16_t cx = SCREEN_WIDTH / 2 + shifts[shiftStep][0], cy = SCREEN_HEIGHT / 2 + shifts[shiftStep][1];
  gfx->fillScreen(0);
  switch (mode) {
    case ScreenMode::media: {
      const int16_t y = cy - 25;
      // Speaker: a box and a cone, then three sound waves.
      gfx->fillRoundRect(cx - 92, y - 30, 40, 60, 6, C_WHITE);
      gfx->fillTriangle(cx - 56, y - 30, cx - 10, y - 74, cx - 10, y + 74, C_WHITE);
      gfx->fillTriangle(cx - 56, y - 30, cx - 56, y + 30, cx - 10, y + 74, C_WHITE);
      for (int i = 0; i < 3; i++) arc(cx - 6, y, 38 + i * 30, 13, -42, 42, C_WHITE);
      label("VOLUME", cx, cy + 118, C_GREY);
      break;
    }
    case ScreenMode::ring:
      gfx->fillCircle(cx, cy - 18, 122, C_GREEN);
      handset(cx, cy - 18, 135, C_WHITE);
      label("ANSWER", cx, cy + 150, C_WHITE);
      break;
    case ScreenMode::call:
      gfx->fillCircle(cx, cy - 18, 122, C_RED);
      handset(cx, cy - 6, 270, C_WHITE);
      label("HANG UP", cx, cy + 150, C_WHITE);
      break;
  }
  gfx->flush();
}

void screenBegin() {
  pinMode(SCREEN_EN, OUTPUT);
  digitalWrite(SCREEN_EN, HIGH);  // screen power
  delay(20);
  gfx = new Arduino_Canvas(SCREEN_WIDTH, SCREEN_HEIGHT, panel);
  ok = gfx->begin(40000000);
  if (!ok) {
    Serial.println("screen: failed to start");
    return;
  }
  gfx->setRotation(ROTATION);
  lastUsed = lastShift = millis();
  draw();
  brightness(BRIGHT);
}

void screenMode(ScreenMode m) {
  lastUsed = millis();
  if (m == mode) return;
  mode = m;
  draw();
}

void screenWake() { lastUsed = millis(); }

void screenLoop() {
  if (!ok) return;
  const uint32_t t = millis();
  if (t - lastShift >= SHIFT_EVERY_MS) {
    lastShift = t;
    shiftStep = (shiftStep + 1) % 9;
    draw();
  }
  const bool idle = t - lastUsed >= DIM_AFTER_MS;
  switch (mode) {
    case ScreenMode::media:
      brightness(idle ? DIM : BRIGHT);
      break;
    case ScreenMode::ring: {
      // Pulse, about once a second.
      const float p = 0.5f + 0.5f * sinf(t * (2 * PI / 1100.0f));
      brightness(70 + uint8_t(p * (255 - 70)));
      break;
    }
    case ScreenMode::call:
      brightness(idle ? CALL_DIM : BRIGHT);
      break;
  }
}
