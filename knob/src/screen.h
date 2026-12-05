#pragma once
// The knob's round AMOLED: shows what a press will do, with the Camaro HMI's own icons.
//   media: what a turn adjusts (press = play/pause):
//          volume:  speaker (volume up / down / off) and a volume arc
//          eq:      the preset's EQ curve as five bars, its name, and where it is in the list
//          balance: an arc across the top with the balance point, "Center" / "20% L" / "20% R"
//          brightness / knob: the Pi's screen / this screen's brightness, icon and arc
//   ring:  green circle with the answer phone, pulsing          (press = answer)
//   call:  red circle with the hang-up phone                   (press = hang up)
#include <stdint.h>

enum class ScreenMode { media, ring, call };

void screenBegin();
void screenMode(ScreenMode m);
void screenVolume(int percent);      // 0-100, or -1: no volume control (no arc)
void screenAccent(uint32_t rgb);     // the app's accent color (0xRRGGBB), for the media arc
// What a turn adjusts (media mode): "volume", "eq PRESET COUNT G1,G2,G3,G4,G5 NAME" (gains in
// dB), "balance -100..100", "brightness 0..100", "knob 0..100".
void screenShow(const char *page);
void screenMuted(bool muted);        // music muted (volume screen) / microphone muted (call screen)
void screenBrightness(int percent);  // this screen's brightness, 10-100
void screenWake();                   // the knob was used: full brightness
void screenLoop();                   // drawing, dimming, ring pulse, burn-in shift
