SUMMARY = "BlueZ settings for a car head unit"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://camaro.conf"
S = "${WORKDIR}"

do_install() {
    install -d ${D}${sysconfdir}/bluetooth/main.conf.d
    install -m 0644 ${WORKDIR}/camaro.conf ${D}${sysconfdir}/bluetooth/main.conf.d/
}

FILES:${PN} = "${sysconfdir}/bluetooth"
