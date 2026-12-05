#pragma once
// The knob's round AMOLED: shows what a press will do.
//   media: white speaker, "VOLUME"    (turn = music volume, press = play/pause)
//   ring:  pulsing green phone        (press = answer)
//   call:  red hang-up phone          (press = hang up)

enum class ScreenMode { media, ring, call };

void screenBegin();
void screenMode(ScreenMode m);
void screenWake();  // the knob was used: full brightness
void screenLoop();  // dimming, ring pulse, burn-in shift
