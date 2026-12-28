#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Please run this script as your normal user (not with sudo). It will prompt for sudo when needed."
    exit 1
fi

TARGET_USER="$USER"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== ASUS ZenBook Webcam Toggle Installer (Fedora / KDE Plasma) ==="

# 1. Auto-detect webcam USB Bus ID
BUS_ID=""
for dev in /sys/bus/usb/devices/*; do
    if [[ -f "$dev/product" ]] && grep -qiE "UVC|WebCam|Camera" "$dev/product"; then
        BUS_ID=$(basename "$dev")
        PRODUCT_NAME=$(cat "$dev/product")
        echo "Detected Camera: $PRODUCT_NAME (USB Bus ID: $BUS_ID)"
        break
    fi
done

if [[ -z "$BUS_ID" ]]; then
    echo "Could not auto-detect an internal UVC webcam."
    read -rp "Enter your webcam USB Bus ID manually (e.g., 1-3): " BUS_ID
fi

if [[ ! "$BUS_ID" =~ ^[0-9]+(-[0-9]+)*(\.[0-9]+)*$ ]]; then
    echo "Invalid webcam USB Bus ID: $BUS_ID"
    exit 1
fi

# 2. Check for Windows Hello IR interface
IR_INTERFACE=""
for iface in /sys/bus/usb/devices/"$BUS_ID":*/interface; do
    if [[ -f "$iface" ]] && grep -qi "IR" "$iface"; then
        IR_INTERFACE=$(basename "$(dirname "$iface")")
        echo "Detected Windows Hello IR Sensor on interface: $IR_INTERFACE"
        break
    fi
done

DISABLE_IR="n"
if [[ -n "$IR_INTERFACE" ]]; then
    read -rp "Do you want to permanently disable the Windows Hello IR camera ($IR_INTERFACE)? [Y/n]: " DISABLE_IR
    DISABLE_IR=${DISABLE_IR:-Y}
fi

if [[ -n "$IR_INTERFACE" ]] && [[ ! "$IR_INTERFACE" =~ ^[0-9]+(-[0-9]+)*(\.[0-9]+)*:[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid IR interface ID: $IR_INTERFACE"
    exit 1
fi

# 3. Install script & configuration
echo "Installing system files..."
sudo install -Dm755 "$SCRIPT_DIR/src/zenbook-webcam-toggle" /usr/local/bin/zenbook-webcam-toggle
sudo install -Dm755 "$SCRIPT_DIR/src/zenbook-webcam-control" /usr/local/libexec/zenbook-webcam-control
{
    echo "BUS_ID=\"$BUS_ID\""
    [[ -n "$IR_INTERFACE" ]] && echo "IR_INTERFACE=\"$IR_INTERFACE\""
} | sudo tee /etc/zenbook-webcam.conf >/dev/null
sudo chmod 0644 /etc/zenbook-webcam.conf

# 4. Configure dedicated group & strict sudoers rule
sudo groupadd -f webcam-toggle
sudo usermod -aG webcam-toggle "$TARGET_USER"

cat << 'EOF' | sudo tee /etc/sudoers.d/zenbook-webcam-toggle >/dev/null
%webcam-toggle ALL=(root) NOPASSWD: /usr/local/libexec/zenbook-webcam-control bind, /usr/local/libexec/zenbook-webcam-control unbind, /usr/local/libexec/zenbook-webcam-control state enabled, /usr/local/libexec/zenbook-webcam-control state disabled
EOF
sudo chmod 0440 /etc/sudoers.d/zenbook-webcam-toggle
sudo visudo -c >/dev/null

# 5. Install systemd persistence service
sudo install -Dm644 "$SCRIPT_DIR/src/webcam-persist.service" /etc/systemd/system/webcam-persist.service
sudo systemctl daemon-reload
sudo systemctl enable webcam-persist.service >/dev/null

# 6. Optional udev rule for IR camera
if [[ "$DISABLE_IR" =~ ^[Yy]$ ]] && [[ -n "$IR_INTERFACE" ]]; then
    cat << EOF | sudo tee /etc/udev/rules.d/99-zenbook-disable-ir.rules >/dev/null
ACTION=="bind|add", SUBSYSTEM=="usb", KERNEL=="$IR_INTERFACE", DRIVER=="uvcvideo", RUN+="/usr/local/libexec/zenbook-webcam-control unbind-ir"
EOF
    sudo udevadm control --reload-rules
    sudo /usr/local/libexec/zenbook-webcam-control unbind-ir
    echo "Windows Hello IR camera ($IR_INTERFACE) disabled."
fi

# 7. Register KDE Plasma 6 shortcut automatically
if command -v kwriteconfig6 &>/dev/null; then
    echo "Registering Fn+F10 (WebCam) shortcut in KDE Plasma 6..."
    mkdir -p "$HOME/.local/share/applications"
    cat << 'EOF' > "$HOME/.local/share/applications/zenbook-webcam-toggle.desktop"
[Desktop Entry]
Type=Application
Name=Toggle ZenBook Webcam
Exec=/usr/local/bin/zenbook-webcam-toggle
Icon=camera-web
NoDisplay=true
EOF
    kwriteconfig6 --file kglobalshortcutsrc --group "services" --group "zenbook-webcam-toggle.desktop" --key "_launch" "WebCam"
    echo "Shortcut bound to WebCam key (Fn+F10)."
fi

echo ""
echo "Installation complete!"
echo "NOTE: Because you were added to the 'webcam-toggle' group, please log out and log back in once for passwordless Fn+F10 toggling to take effect."
