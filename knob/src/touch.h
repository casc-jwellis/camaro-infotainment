#pragma once
// The knob's touch screen: recognises swipes and taps. A press of the knob also touches the
// screen, and turning it may, so a touch during a press or a turn counts as neither.

enum class Swipe { none, up, down, left, right, tap };

void touchBegin();
// Call often; returns a finished swipe or tap. `pressed`: the knob's button is down; `turned`:
// the knob turned since the last call.
Swipe touchLoop(bool pressed, bool turned);
