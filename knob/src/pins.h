#pragma once
// LILYGO T-Encoder-Pro pins (from LILYGO's libraries/Mylibrary/pin_config.h).

#define KNOB_DATA_A 1
#define KNOB_DATA_B 2
#define KNOB_KEY 0  // also the ESP32-S3 BOOT pin: hold the knob down while plugging in = download mode

#define BUZZER_DATA 17

#define SCREEN_EN 3  // AMOLED power (VCI EN)
#define SCREEN_CS 10
#define SCREEN_SCLK 12
#define SCREEN_SDIO0 11
#define SCREEN_SDIO1 13
#define SCREEN_SDIO2 7
#define SCREEN_SDIO3 14
#define SCREEN_RST 4
#define SCREEN_WIDTH 390
#define SCREEN_HEIGHT 390

#define IIC_SDA 5
#define IIC_SCL 6
#define TOUCH_INT 9
#define TOUCH_RST 8
