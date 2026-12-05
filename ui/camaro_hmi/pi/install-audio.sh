#!/bin/sh
# Installs the Camaro HMI's sound processing (EQ presets and balance) into PipeWire for this
# user: pi/pipewire/60-camaro-eq.conf -> ~/.config/pipewire/pipewire.conf.d/, then restarts
# PipeWire. Undo with: pi/install-audio.sh --remove
set -e
here=$(cd "$(dirname "$0")" && pwd)
dir="${XDG_CONFIG_HOME:-$HOME/.config}/pipewire/pipewire.conf.d"
conf="$dir/60-camaro-eq.conf"

if [ "$1" = "--remove" ]; then
    rm -f "$conf"
    echo "Removed $conf"
else
    # The EQ sits in front of the speakers as a WirePlumber 0.5 "smart filter".
    wp=$(wireplumber --version 2>/dev/null | sed -n 's/.*libwireplumber \([0-9.]*\).*/\1/p' | head -n1)
    case "$wp" in
        0.4*|0.3*) echo "WirePlumber $wp is too old for the EQ (needs 0.5 or newer)." >&2; exit 1 ;;
    esac
    mkdir -p "$dir"
    cp "$here/pipewire/60-camaro-eq.conf" "$conf"
    echo "Installed $conf"
fi

echo "Restarting PipeWire (Bluetooth audio reconnects in a few seconds)..."
systemctl --user restart pipewire pipewire-pulse wireplumber
sleep 2
if [ "$1" != "--remove" ]; then
    if pw-cli ls Node 2>/dev/null | grep -q 'node.name = "camaro_eq"'; then
        echo "EQ is running."
    else
        echo "The EQ did not start: see journalctl --user -u pipewire -n 30" >&2
        exit 1
    fi
fi
