# Building the image

## Build machine

- Linux (Ubuntu 22.04/24.04 LTS is easiest) or Windows 11 + WSL2 Ubuntu
- 16 GB+ RAM (32 GB better), 8+ cores, **250 GB free disk** (SSD)
- First build: several hours. Rebuilds: minutes, thanks to sstate cache.

Install the Yocto host packages listed in the Yocto Project Quick Build guide for your
Yocto release, plus `repo`.

## Steps

```bash
scripts/setup-build.sh <agl-release-branch>
cd agl
source meta-agl/scripts/aglsetup.sh -m raspberrypi5 -b build-rpi5 agl-demo agl-devel
bitbake-layers add-layer ../meta-camaro
cat ../conf/local.conf.append >> conf/local.conf
bitbake agl-ivi-demo-flutter
```

The image ends up in `build-rpi5/tmp/deploy/images/raspberrypi5/`.
Flash the `.wic.xz` with Raspberry Pi Imager or `bmaptool`.

`agl-devel` adds SSH and debugging tools; drop it for the final in-car image.

## Before building: try a prebuilt image

AGL publishes snapshot/release images for Raspberry Pi 5 on download.automotivelinux.org.
Flash one first to check the screen, touch and phone pairing on your bench.

## Prebuilt AGL image (try this first)

AGL **Vimba 22.0.1** (stable), Flutter demo for the Pi 5 (~1.3 GB compressed):

- Folder: https://download.automotivelinux.org/AGL/release/vimba/22.0.1/raspberrypi5/deploy/images/raspberrypi5/
- Image: `agl-ivi-demo-flutter-raspberrypi5.wic.zst` (+ `.sha256sum`, `.bmap`)
- A Qt demo (`agl-ivi-demo-qt-...`) is in the same folder. `walleye/` holds development
  snapshots of the next release; stick with the stable one for now.

Writing it to a microSD from Pi OS running on the NVMe (keeps Pi OS intact):

```bash
cd ~/Downloads
wget https://download.automotivelinux.org/AGL/release/vimba/22.0.1/raspberrypi5/deploy/images/raspberrypi5/agl-ivi-demo-flutter-raspberrypi5.wic.zst
wget https://download.automotivelinux.org/AGL/release/vimba/22.0.1/raspberrypi5/deploy/images/raspberrypi5/agl-ivi-demo-flutter-raspberrypi5.wic.zst.sha256sum
sha256sum agl-ivi-demo-flutter-raspberrypi5.wic.zst   # compare with the .sha256sum file
lsblk                                                 # the SD card is mmcblk0; make sure
zstd -dc agl-ivi-demo-flutter-raspberrypi5.wic.zst | sudo dd of=/dev/mmcblk0 bs=4M status=progress conv=fsync
```

The Pi 5 tries the SD card first by default (`BOOT_ORDER=0xf461`). Check with
`rpi-eeprom-config`; if NVMe is listed first, the Pi will keep booting Pi OS. Remove the SD
card to get back to Pi OS.

### Installing AGL on the NVMe instead

Fine for a dedicated Pi (faster boot, more durable). You can't overwrite the drive you're
booted from, so boot something else first: a microSD with Raspberry Pi OS (kept afterwards as a
rescue/flashing card), or Raspberry Pi Imager's network install (hold Shift at power-on) with
the image on a USB stick.

From Pi OS on the SD card the NVMe is `/dev/nvme0n1`:

```bash
zstd -dc agl-ivi-demo-flutter-raspberrypi5.wic.zst | sudo dd of=/dev/nvme0n1 bs=4M status=progress conv=fsync
```

Then check `cmdline.txt` on the image's boot partition (`/dev/nvme0n1p1`): meta-raspberrypi
images normally say `root=/dev/mmcblk0p2` (the SD card). Change it to `root=/dev/nvme0n1p2`
or AGL won't find its root filesystem when booted from NVMe. The AGL root partition is small;
the rest of the 1 TB is free for a media partition later (roadmap step 5).

### Screen orientation

The AGL IVI demos are built for a portrait 1080x1920 screen: `/etc/xdg/weston/weston.ini` is
an alternatives symlink to `weston.ini.default`, which has `transform=rotate-90` on HDMI-A-1
(from `weston-ini-conf.bb` in meta-agl-core, `WESTON_DISPLAYS ?= "hdmi-a-1-90"`). On a
landscape screen the picture comes up 90° off.

- On the Vimba **Flutter** image, `weston.ini` links to `weston.ini.flutter` (no landscape
  variant is installed). Fix: edit `/etc/xdg/weston/weston.ini.flutter` (the file, not the
  link) and change `transform=rotate-90` to `transform=normal`, then reboot.
- On images that ship `weston.ini.landscape`:
  `ln -sf /etc/xdg/weston/weston.ini.landscape /etc/xdg/weston/weston.ini` and reboot.
- In our own build: install the `weston-ini-conf-landscape` package (higher alternatives
  priority) or set `WESTON_DISPLAYS = "hdmi-a-1-0"`. To be done in meta-camaro at roadmap step 4.
- The demo UI is laid out for 1080x1920 portrait and will look cramped at 1024x600 landscape;
  our own UI is designed for landscape.
