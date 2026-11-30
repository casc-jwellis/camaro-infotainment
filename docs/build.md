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
