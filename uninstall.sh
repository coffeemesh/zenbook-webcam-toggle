#!/usr/bin/env bash
set -euo pipefail

echo "Uninstalling ZenBook Webcam Toggle..."

# Re-bind camera if currently disabled
if [[ -f /etc/zenbook-webcam.conf ]]; then
    source /etc/zenbook-webcam.conf
    if [[ -n "${BUS_ID:-}" ]] && [[ ! -e "/sys/bus/usb/drivers/usb/$BUS_ID" ]]; then
        echo "$BUS_ID" | sudo tee /sys/bus/usb/drivers/usb/bind >/dev/null || true
    fi
fi

sudo systemctl disable --now webcam-persist.service 2>/dev/null || true
sudo rm -f /etc/systemd/system/webcam-persist.service
sudo rm -f /etc/udev/rules.d/99-zenbook-disable-ir.rules
sudo rm -f /etc/sudoers.d/zenbook-webcam-toggle
sudo rm -f /usr/local/bin/zenbook-webcam-toggle
sudo rm -f /etc/zenbook-webcam.conf
sudo rm -f /var/lib/zenbook-webcam-state
rm -f "$HOME/.local/share/applications/zenbook-webcam-toggle.desktop"

sudo systemctl daemon-reload
sudo udevadm control --reload-rules

echo "Uninstalled cleanly. Reboot to restore default IR camera behavior if it was disabled."
