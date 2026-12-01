# Pi 5 boot config additions for the car (edit to match your hardware).
do_deploy:append() {
    CONFIG=${DEPLOYDIR}/${BOOTFILES_DIR_NAME}/config.txt
    echo "" >> $CONFIG
    echo "# --- meta-camaro ---" >> $CONFIG
    # Display is a 7" 1024x600 HDMI + USB touch monitor: no overlay needed.
    # If the screen powers up after the Pi and stays blank, add vc4.force_hotplug=1 to the
    # kernel command line (hdmi_force_hotplug in config.txt is ignored by the KMS driver).
    # Audio is the USB Sound Blaster Play! 3: no overlay needed.
    # Allow full USB current when powered from a 5V/5A automotive converter
    echo "usb_max_current_enable=1" >> $CONFIG
}
