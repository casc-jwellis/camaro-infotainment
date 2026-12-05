#pragma once
// The knob's round AMOLED: shows what a press will do, with the Camaro HMI's own icons.
//   media: speaker (volume up / down / off) and a volume arc   (press = play/pause)
//   ring:  green circle with the answer phone, pulsing          (press = answer)
//   call:  red circle with the hang-up phone and a call volume arc (press = hang up)
#include <stdint.h>

enum class ScreenMode { media, ring, call };

void screenBegin();
void screenMode(ScreenMode m);
void screenVolume(int percent);      // 0-100, or -1: no volume control (no arc)
void screenAccent(uint32_t rgb);     // the app's accent color (0xRRGGBB), for the media arc
void screenWake();                   // the knob was used: full brightness
void screenLoop();                   // drawing, dimming, ring pulse, burn-in shift
