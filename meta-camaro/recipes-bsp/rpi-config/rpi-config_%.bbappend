# Pi 5 boot config additions for the car (edit to match your hardware).
do_deploy:append() {
    CONFIG=${DEPLOYDIR}/${BOOTFILES_DIR_NAME}/config.txt
    echo "" >> $CONFIG
    echo "# --- meta-camaro ---" >> $CONFIG
    # Waveshare 7-DSI-TOUCH-C on DSI1: put the exact overlay line from Waveshare's wiki here, e.g.
    # echo "dtoverlay=vc4-kms-dsi-waveshare-panel,<panel-option>,dsi1" >> $CONFIG
    # Audio is the USB Sound Blaster Play! 3: no overlay needed.
    # Allow full USB current when powered from a 5V/5A automotive converter
    echo "usb_max_current_enable=1" >> $CONFIG
}
