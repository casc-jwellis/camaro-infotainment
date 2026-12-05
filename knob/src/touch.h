#pragma once
// The knob's touch screen: recognises swipes (a press of the knob also touches the screen, so
// taps are not used).

enum class Swipe { none, up, down, left, right };

void touchBegin();
// Call often; returns a finished swipe. `pressed`: the knob's button is down (that touch is a
// press, not a swipe).
Swipe touchLoop(bool pressed);
