SUMMARY = "PipeWire echo cancellation for hands-free calls"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://60-echo-cancel.conf"
S = "${WORKDIR}"

do_install() {
    install -d ${D}${datadir}/pipewire/pipewire.conf.d
    install -m 0644 ${WORKDIR}/60-echo-cancel.conf ${D}${datadir}/pipewire/pipewire.conf.d/
}

FILES:${PN} = "${datadir}/pipewire/pipewire.conf.d"
RDEPENDS:${PN} = "pipewire"
