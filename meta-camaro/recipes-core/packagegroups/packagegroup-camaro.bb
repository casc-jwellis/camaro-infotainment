SUMMARY = "Extra packages for the Camaro infotainment image"
LICENSE = "MIT"

inherit packagegroup

# Video playback: GStreamer covers most local files (H.264/AAC in MP4/MKV).
# gstreamer1.0-libav needs LICENSE_FLAGS_ACCEPTED += "commercial" (see docs/build.md).
RDEPENDS:${PN} = " \
    gstreamer1.0-plugins-base \
    gstreamer1.0-plugins-good \
    gstreamer1.0-plugins-bad \
    gstreamer1.0-libav \
    camaro-pipewire-config \
    camaro-bluez-config \
    alsa-utils \
    usbutils \
"
