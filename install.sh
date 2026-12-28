#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Please run this script as your normal user (not with sudo). It will prompt for sudo when needed."
    exit 1
fi

TARGET_USER="$(id -un)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONTROL_SRC="$SCRIPT_DIR/src/zenbook-webcam-control"
TOGGLE_SRC="$SCRIPT_DIR/src/zenbook-webcam-toggle"
SERVICE_SRC="$SCRIPT_DIR/src/webcam-persist.service"

validate_usb_id() {
    [[ "$1" =~ ^[0-9]+(-[0-9]+)*(\.[0-9]+)*$ ]]
}

validate_ir_interface() {
    [[ "$1" =~ ^[0-9]+(-[0-9]+)*(\.[0-9]+)*:[0-9]+\.[0-9]+$ ]]
}

choose_index() {
    local prompt="$1"
    shift
    local -a labels=("$@")
    local answer i

    if ((${#labels[@]} == 1)); then
        printf '0\n'
        return
    fi

    echo "$prompt" >&2
    for i in "${!labels[@]}"; do
        printf '  %d) %s\n' "$((i + 1))" "${labels[$i]}" >&2
    done

    while true; do
        read -rp "Choose a number: " answer
        if [[ "$answer" =~ ^[0-9]+$ ]] &&
           ((answer >= 1 && answer <= ${#labels[@]})); then
            printf '%d\n' "$((answer - 1))"
            return
        fi
        echo "Invalid selection." >&2
    done
}

echo "=== ASUS ZenBook Webcam Toggle Installer (Fedora / KDE Plasma) ==="

for file in "$CONTROL_SRC" "$TOGGLE_SRC" "$SERVICE_SRC"; do
    [[ -f "$file" ]] || {
        echo "Required file is missing: $file" >&2
        exit 1
    }
done

command -v flock >/dev/null 2>&1 || {
    echo "The flock command is required." >&2
    exit 1
}

# Find possible camera devices.
shopt -s nullglob
device_paths=()
device_ids=()
device_labels=()

for dev in /sys/bus/usb/devices/*; do
    if [[ -f "$dev/product" ]] &&
       grep -qiE 'UVC|WebCam|Camera' "$dev/product"; then
        id="$(basename "$dev")"
        product="$(cat "$dev/product")"
        device_paths+=("$dev")
        device_ids+=("$id")
        device_labels+=("$id — $product")
    fi
done

if ((${#device_ids[@]})); then
    selected_index="$(choose_index \
        "Select the webcam device:" "${device_labels[@]}")"
    BUS_ID="${device_ids[$selected_index]}"
else
    echo "No matching webcam product name was detected."
    read -rp "Enter the webcam USB Bus ID (e.g., 1-3): " BUS_ID
fi

if ! validate_usb_id "$BUS_ID" ||
   [[ ! -e "/sys/bus/usb/devices/$BUS_ID" ]]; then
    echo "Invalid or unavailable USB device ID: $BUS_ID" >&2
    exit 1
fi

# Find possible IR interfaces under the selected USB device.
ir_ids=()
ir_labels=()

for iface in /sys/bus/usb/devices/"$BUS_ID":*/interface; do
    [[ -f "$iface" ]] || continue
    if grep -qi "IR" "$iface"; then
        id="$(basename "$(dirname "$iface")")"
        ir_ids+=("$id")
        ir_labels+=("$id — $(cat "$iface")")
    fi
done

IR_INTERFACE=""
DISABLE_IR="n"

if ((${#ir_ids[@]})); then
    selected_index="$(choose_index \
        "Select the IR interface:" "${ir_labels[@]}")"
    IR_INTERFACE="${ir_ids[$selected_index]}"

    read -rp "Disable this IR interface ($IR_INTERFACE) on device events? [Y/n]: " DISABLE_IR
    DISABLE_IR="${DISABLE_IR:-Y}"
fi

if [[ -n "$IR_INTERFACE" ]] &&
   ! validate_ir_interface "$IR_INTERFACE"; then
    echo "Invalid IR interface ID: $IR_INTERFACE" >&2
    exit 1
fi

# Check the account name before placing it in sudoers syntax.
if [[ ! "$TARGET_USER" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "The account name cannot safely be written to the sudoers rule." >&2
    exit 1
fi

echo "Selected webcam: $BUS_ID"
[[ -n "$IR_INTERFACE" ]] && echo "Selected IR interface: $IR_INTERFACE"

echo "Installing system files..."
sudo install -o root -g root -Dm755 "$TOGGLE_SRC" \
    /usr/local/bin/zenbook-webcam-toggle
sudo install -o root -g root -Dm755 "$CONTROL_SRC" \
    /usr/local/libexec/zenbook-webcam-control

{
    printf 'BUS_ID="%s"\n' "$BUS_ID"
    if [[ -n "$IR_INTERFACE" ]]; then
        printf 'IR_INTERFACE="%s"\n' "$IR_INTERFACE"
    fi
} | sudo tee /etc/zenbook-webcam.conf >/dev/null

sudo chown root:root /etc/zenbook-webcam.conf
sudo chmod 0644 /etc/zenbook-webcam.conf

# Install a rule for this user and this single helper action only.
sudo install -d -o root -g root -m 0755 /etc/sudoers.d
sudoers_stage="/etc/sudoers.d/zenbook-webcam-toggle.new"

printf '%s ALL=(root) NOPASSWD: /usr/local/libexec/zenbook-webcam-control toggle\n' \
    "$TARGET_USER" |
    sudo tee "$sudoers_stage" >/dev/null

sudo chown root:root "$sudoers_stage"
sudo chmod 0440 "$sudoers_stage"

if ! sudo visudo -cf "$sudoers_stage"; then
    sudo rm -f "$sudoers_stage"
    echo "Invalid sudoers rule; installation stopped." >&2
    exit 1
fi

sudo mv -f "$sudoers_stage" /etc/sudoers.d/zenbook-webcam-toggle
sudo visudo -c >/dev/null

# Store the installing account for uninstall cleanup.
printf '%s\n' "$TARGET_USER" |
    sudo tee /var/lib/zenbook-webcam-installed-user >/dev/null
sudo chown root:root /var/lib/zenbook-webcam-installed-user
sudo chmod 0600 /var/lib/zenbook-webcam-installed-user

# Install and enable boot-time state restoration.
sudo install -o root -g root -Dm644 "$SERVICE_SRC" \
    /etc/systemd/system/webcam-persist.service
sudo systemctl daemon-reload
sudo systemctl enable webcam-persist.service >/dev/null

# Optionally disable the selected IR interface on udev events.
if [[ "$DISABLE_IR" =~ ^[Yy]$ ]] && [[ -n "$IR_INTERFACE" ]]; then
    cat <<EOF | sudo tee /etc/udev/rules.d/99-zenbook-disable-ir.rules >/dev/null
ACTION=="bind|add", SUBSYSTEM=="usb", KERNEL=="$IR_INTERFACE", DRIVER=="uvcvideo", RUN+="/usr/local/libexec/zenbook-webcam-control unbind-ir"
EOF

    sudo chown root:root /etc/udev/rules.d/99-zenbook-disable-ir.rules
    sudo chmod 0644 /etc/udev/rules.d/99-zenbook-disable-ir.rules
    sudo udevadm control --reload-rules
    sudo /usr/local/libexec/zenbook-webcam-control unbind-ir
fi

# Register KDE shortcut if the configuration tool is available.
if command -v kwriteconfig6 >/dev/null 2>&1; then
    mkdir -p "$HOME/.local/share/applications"

    cat <<'EOF' > "$HOME/.local/share/applications/zenbook-webcam-toggle.desktop"
[Desktop Entry]
Type=Application
Name=Toggle ZenBook Webcam
Exec=/usr/local/bin/zenbook-webcam-toggle
Icon=camera-web
NoDisplay=true
EOF

    kwriteconfig6 \
        --file kglobalshortcutsrc \
        --group services \
        --group zenbook-webcam-toggle.desktop \
        --key _launch "WebCam"
fi

echo
echo "Installation complete."
echo "Log out and back in if this account was previously added to webcam-toggle."
