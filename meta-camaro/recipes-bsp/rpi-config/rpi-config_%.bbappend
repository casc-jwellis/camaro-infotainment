# Pi 5 boot config additions for the car (edit to match your hardware).
do_deploy:append() {
    CONFIG=${DEPLOYDIR}/${BOOTFILES_DIR_NAME}/config.txt
    echo "" >> $CONFIG
    echo "# --- meta-camaro ---" >> $CONFIG
    # Uncomment the line for your DAC HAT, e.g. HiFiBerry DAC+:
    # echo "dtoverlay=hifiberry-dacplus" >> $CONFIG
    # Allow full USB current when powered from a 5V/5A automotive converter
    echo "usb_max_current_enable=1" >> $CONFIG
}
