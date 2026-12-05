#include "screen.h"

#include <Arduino.h>
#include <Arduino_GFX_Library.h>
#include <math.h>

#include "font.h"
#include "icons.h"
#include "pins.h"

// ---- Settings ----
static const uint8_t ROTATION = 0;          // 0-3: turn the picture to match how the knob is mounted
static uint8_t BRIGHT = 0xD0;               // normal brightness (0-255), set by the app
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
static int volume = -1;
enum class Page { volume, eq, balance, brightness, knob };
static Page page = Page::volume;
static int eqIndex = 0, eqCount = 1, balance = 0, level100 = 0;
static bool muted = false;
static int8_t eqGains[5] = {0, 0, 0, 0, 0};
static char eqName[32] = "";
static uint32_t lastUsed = 0, lastShift = 0, lastDraw = 0;
static uint8_t shiftStep = 0;
static bool dirty = true;
static int16_t level = -1;  // brightness last sent

static uint16_t rgb(uint32_t c) { return ((c >> 8) & 0xF800) | ((c >> 5) & 0x07E0) | ((c >> 3) & 0x001F); }
// The app's colors (lib/theme.dart).
static const uint16_t C_WHITE = 0xFFFF;
static uint16_t C_ACCENT = rgb(0xD0343B);  // Bolero Red, until the app says
static const uint16_t C_OK = rgb(0x4CB77D);      // HmiColors.ok: answer
static const uint16_t C_DANGER = rgb(0xE5484D);  // HmiColors.danger: hang up
static const uint16_t C_TRACK = rgb(0x2B2F37);   // HmiColors.outline: empty part of a bar
static const uint16_t C_GREY = rgb(0x959BA6);    // HmiColors.textDim

static void brightness(uint8_t b) {
  if (b == level) return;
  level = b;
  panel->setBrightness(b);
}

static uint16_t blend(uint16_t fg, uint16_t bg, uint8_t a) {
  const uint32_t r = ((fg >> 11) * a + (bg >> 11) * (255 - a)) / 255;
  const uint32_t g = (((fg >> 5) & 63) * a + ((bg >> 5) & 63) * (255 - a)) / 255;
  const uint32_t b = ((fg & 31) * a + (bg & 31) * (255 - a)) / 255;
  return (r << 11) | (g << 5) | b;
}

// An icon centred on (cx, cy), smooth-edged against a plain background.
static void icon(const Icon &ic, int16_t cx, int16_t cy, uint16_t fg, uint16_t bg) {
  const int16_t x0 = cx - ic.size / 2, y0 = cy - ic.size / 2;
  const uint8_t *p = ic.alpha;
  for (int16_t y = 0; y < ic.size; y++) {
    for (int16_t x = 0; x < ic.size; x++) {
      const uint8_t a = *p++;
      if (a) gfx->drawPixel(x0 + x, y0 + y, a == 255 ? fg : blend(fg, bg, a));
    }
  }
}

// Text in the app's font, centred on cx, with its baseline at y.
static int16_t textWidth(const char *s) {
  int16_t w = 0;
  for (; *s; s++) {
    if (*s >= 32 && *s < 127) w += font_glyphs[*s - 32].advance;
  }
  return w;
}

static void text(const char *s, int16_t cx, int16_t y, uint16_t fg, uint16_t bg = 0) {
  int16_t x = cx - textWidth(s) / 2;
  for (; *s; s++) {
    if (*s < 32 || *s >= 127) continue;
    const Glyph &g = font_glyphs[*s - 32];
    const uint8_t *p = font_alpha + g.offset;
    for (int16_t j = 0; j < g.h; j++) {
      for (int16_t i = 0; i < g.w; i++) {
        const uint8_t a = *p++;
        if (a) gfx->drawPixel(x + g.x + i, y + g.y + j, a == 255 ? fg : blend(fg, bg, a));
      }
    }
    x += g.advance;
  }
}

// A thick arc with round ends (angles in degrees, 0 = right, 90 = down).
static void arc(float cx, float cy, float r, float t, float a0, float a1, uint16_t c) {
  const float step = max(0.5f, float((t / 5) / r * 180 / PI));
  for (float a = a0; a <= a1 + 0.01f; a += step) {
    const float rad = a * DEG_TO_RAD;
    gfx->fillCircle(cx + r * cosf(rad), cy + r * sinf(rad), t / 2, c);
  }
}

// A level around the edge: 270 degrees, open at the bottom, filling clockwise.
static void levelArc(int16_t cx, int16_t cy, int percent, uint16_t c) {
  if (percent < 0) return;
  const float R = 176, T = 18, start = 135, sweep = 270;
  arc(cx, cy, R, T, start, start + sweep, C_TRACK);
  if (percent > 0) arc(cx, cy, R, T, start, start + sweep * percent / 100.0f, c);
}

// The EQ preset: its curve as five bars around a zero line, its name, and dots for where it is
// in the list of presets.
static void eqPage(int16_t cx, int16_t cy) {
  const int16_t zero = cy - 40, spacing = 54, bw = 30, perDb = 9;
  gfx->fillRect(cx - 140, zero - 1, 280, 3, C_TRACK);
  for (int i = 0; i < 5; i++) {
    const int16_t x = cx + (i - 2) * spacing - bw / 2, h = abs(eqGains[i]) * perDb;
    if (h == 0) gfx->fillRoundRect(x, zero - 4, bw, 8, 4, C_ACCENT);
    else gfx->fillRoundRect(x, eqGains[i] > 0 ? zero - h : zero, bw, h, 6, C_ACCENT);
  }
  text(eqName, cx, cy + 72, C_WHITE);
  const int16_t gap = 20, x0 = cx - (eqCount - 1) * gap / 2;
  for (int i = 0; i < eqCount; i++) {
    gfx->fillCircle(x0 + i * gap, cy + 118, i == eqIndex ? 7 : 5, i == eqIndex ? C_ACCENT : C_TRACK);
  }
}

// Balance: an arc across the top, filled from the centre towards the louder side, with a dot
// at the balance point.
static void balancePage(int16_t cx, int16_t cy) {
  const float R = 150, T = 18, mid = 270, span = 70;
  const float at = mid + span * balance / 100.0f;
  arc(cx, cy, R, T, mid - span, mid + span, C_TRACK);
  if (balance != 0) arc(cx, cy, R, T, min(mid, at), max(mid, at), C_ACCENT);
  const float rad = at * DEG_TO_RAD;
  gfx->fillCircle(cx + R * cosf(rad), cy + R * sinf(rad), 15, C_WHITE);
  for (int s = -1; s <= 1; s += 2) {
    const float e = (mid + s * (span + 12)) * DEG_TO_RAD;
    text(s < 0 ? "L" : "R", cx + R * cosf(e), cy + R * sinf(e) + 52, C_GREY);
  }
  char label[16];
  if (abs(balance) < 3) snprintf(label, sizeof label, "Center");
  else snprintf(label, sizeof label, "%d%% %c", abs(balance), balance < 0 ? 'L' : 'R');
  text(label, cx, cy + 34, C_WHITE);
}

static void draw() {
  static const int8_t shifts[][2] = {{0, 0}, {3, 0}, {3, 3}, {0, 3}, {-3, 3}, {-3, 0}, {-3, -3}, {0, -3}, {3, -3}};
  const int16_t cx = SCREEN_WIDTH / 2 + shifts[shiftStep][0], cy = SCREEN_HEIGHT / 2 + shifts[shiftStep][1];
  gfx->fillScreen(0);
  switch (mode) {
    case ScreenMode::media:
      if (page == Page::eq) {
        eqPage(cx, cy);
      } else if (page == Page::balance) {
        balancePage(cx, cy);
      } else if (page == Page::brightness || page == Page::knob) {
        icon(page == Page::brightness ? ICON_BRIGHTNESS : ICON_KNOB, cx, cy, C_WHITE, 0);
        levelArc(cx, cy, level100, C_ACCENT);
      } else {
        // Same icon as the app's volume bar; muted: crossed out, arc greyed.
        icon(muted || volume <= 0 ? ICON_VOLUME_OFF : (volume < 50 ? ICON_VOLUME_DOWN : ICON_VOLUME_UP), cx, cy,
             C_WHITE, 0);
        levelArc(cx, cy, volume, muted ? C_GREY : C_ACCENT);
      }
      break;
    case ScreenMode::ring:
      // The app's Answer button.
      gfx->fillCircle(cx, cy, 145, C_OK);
      icon(ICON_CALL, cx, cy, C_WHITE, C_OK);
      break;
    case ScreenMode::call:
      // The app's Hang up button.
      gfx->fillCircle(cx, cy, 145, C_DANGER);
      icon(ICON_CALL_END, cx, cy, C_WHITE, C_DANGER);
      if (muted) {  // the microphone is muted: a badge below the phone
        gfx->fillCircle(cx, cy + 92, 36, C_WHITE);
        icon(ICON_MIC_OFF, cx, cy + 92, C_DANGER, C_WHITE);
      }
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
  dirty = false;
  brightness(BRIGHT);
}

void screenMode(ScreenMode m) {
  lastUsed = millis();
  if (m == mode) return;
  mode = m;
  dirty = true;
}

void screenVolume(int percent) {
  percent = constrain(percent, -1, 100);
  if (percent == volume) return;
  volume = percent;
  dirty = true;
}

void screenAccent(uint32_t c) {
  const uint16_t c565 = rgb(c);
  if (c565 == C_ACCENT) return;
  C_ACCENT = c565;
  dirty = true;
}

void screenShow(const char *spec) {
  lastUsed = millis();
  if (strcmp(spec, "volume") == 0) {
    page = Page::volume;
  } else if (strncmp(spec, "brightness ", 11) == 0) {
    page = Page::brightness;
    level100 = constrain(atoi(spec + 11), 0, 100);
  } else if (strncmp(spec, "knob ", 5) == 0) {
    page = Page::knob;
    level100 = constrain(atoi(spec + 5), 0, 100);
  } else if (strncmp(spec, "balance ", 8) == 0) {
    page = Page::balance;
    balance = constrain(atoi(spec + 8), -100, 100);
  } else if (strncmp(spec, "eq ", 3) == 0) {
    int g[5] = {0}, n = 0;
    if (sscanf(spec + 3, "%d %d %d,%d,%d,%d,%d %n", &eqIndex, &eqCount, &g[0], &g[1], &g[2], &g[3], &g[4], &n) < 7) {
      return;
    }
    eqCount = constrain(eqCount, 1, 12);
    eqIndex = constrain(eqIndex, 0, eqCount - 1);
    for (int i = 0; i < 5; i++) eqGains[i] = constrain(g[i], -6, 6);
    strlcpy(eqName, spec + 3 + n, sizeof eqName);
    page = Page::eq;
  } else {
    return;
  }
  dirty = true;
}

void screenMuted(bool m) {
  if (m == muted) return;
  muted = m;
  dirty = true;
}

void screenBrightness(int percent) {
  BRIGHT = 0x20 + (0xFF - 0x20) * constrain(percent, 10, 100) / 100;
  level = -1;  // send it again
}

void screenWake() { lastUsed = millis(); }

void screenLoop() {
  if (!ok) return;
  const uint32_t t = millis();
  if (t - lastShift >= SHIFT_EVERY_MS) {
    lastShift = t;
    shiftStep = (shiftStep + 1) % 9;
    dirty = true;
  }
  if (dirty && t - lastDraw >= 20) {  // at most ~50 frames a second while the knob turns
    dirty = false;
    lastDraw = t;
    draw();
  }
  const bool idle = t - lastUsed >= DIM_AFTER_MS;
  switch (mode) {
    case ScreenMode::media:
      brightness(idle ? min(DIM, BRIGHT) : BRIGHT);
      break;
    case ScreenMode::ring: {
      // Pulse, about once a second, up to the set brightness.
      const float p = 0.5f + 0.5f * sinf(t * (2 * PI / 1100.0f));
      brightness(BRIGHT * (0.3f + 0.7f * p));
      break;
    }
    case ScreenMode::call:
      brightness(idle ? min(CALL_DIM, BRIGHT) : BRIGHT);
      break;
  }
}
