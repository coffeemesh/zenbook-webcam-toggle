#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Please run this script as your normal user (not with sudo)." >&2
    exit 1
fi

TARGET_USER="$(id -un)"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CONTROL_SRC="$SCRIPT_DIR/src/zenbook-webcam-control"
TOGGLE_SRC="$SCRIPT_DIR/src/zenbook-webcam-toggle"
COMPLETION_SRC="$SCRIPT_DIR/src/zenbook-webcam-toggle.bash-completion"
SERVICE_SRC="$SCRIPT_DIR/src/webcam-persist.service"
EVENT_SERVICE_SRC="$SCRIPT_DIR/src/webcam-event-restore.service"

IR_RULE="/etc/udev/rules.d/99-zenbook-disable-ir.rules"
RESTORE_RULE="/etc/udev/rules.d/99-zenbook-webcam-restore.rules"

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
        printf '%d) %s\n' "$((i + 1))" "${labels[$i]}" >&2
    done

    while true; do
        read -r -p "Choose a number: " answer
        if [[ "$answer" =~ ^[0-9]+$ ]] &&
           ((answer >= 1 && answer <= ${#labels[@]})); then
            printf '%d\n' "$((answer - 1))"
            return
        fi
        echo "Invalid selection." >&2
    done
}

for file in \
    "$CONTROL_SRC" \
    "$TOGGLE_SRC" \
    "$COMPLETION_SRC" \
    "$SERVICE_SRC" \
    "$EVENT_SERVICE_SRC"; do
    [[ -f "$file" ]] || {
        echo "Required file is missing: $file" >&2
        exit 1
    }
done

command -v flock >/dev/null 2>&1 || {
    echo "The flock command is required." >&2
    exit 1
}

command -v sudo >/dev/null 2>&1 || {
    echo "The sudo command is required." >&2
    exit 1
}

if [[ ! "$TARGET_USER" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "The account name cannot safely be written to the sudoers rule." >&2
    exit 1
fi

echo "=== ASUS ZenBook Webcam Toggle Installer (Fedora/KDE Plasma) ==="

shopt -s nullglob
device_ids=()
device_labels=()

for dev in /sys/bus/usb/devices/*; do
    if [[ -f "$dev/product" ]] &&
       grep -qiE 'UVC|WebCam|Camera' "$dev/product"; then
        id="$(basename "$dev")"
        product="$(cat "$dev/product")"
        device_ids+=("$id")
        device_labels+=("$id — $product")
    fi
done

if ((${#device_ids[@]})); then
    selected_index="$(
        choose_index "Select the webcam device:" "${device_labels[@]}"
    )"
    BUS_ID="${device_ids[$selected_index]}"
else
    echo "No matching webcam product name was detected."
    read -r -p "Enter the webcam USB Bus ID (e.g., 1-3): " BUS_ID
fi

if ! validate_usb_id "$BUS_ID" ||
   [[ ! -e "/sys/bus/usb/devices/$BUS_ID" ]]; then
    echo "Invalid or unavailable USB device ID: $BUS_ID" >&2
    exit 1
fi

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
    selected_index="$(
        choose_index "Select the IR interface:" "${ir_labels[@]}"
    )"
    IR_INTERFACE="${ir_ids[$selected_index]}"
    read -r -p "Disable this IR interface ($IR_INTERFACE) on device events? [Y/n]: " \
        DISABLE_IR
    DISABLE_IR="${DISABLE_IR:-Y}"
fi

if [[ -n "$IR_INTERFACE" ]] && ! validate_ir_interface "$IR_INTERFACE"; then
    echo "Invalid IR interface ID: $IR_INTERFACE" >&2
    exit 1
fi

DISABLE_IR_CONF="false"
if [[ "$DISABLE_IR" =~ ^[Yy]$ ]] && [[ -n "$IR_INTERFACE" ]]; then
    DISABLE_IR_CONF="true"
fi

if [[ "$DISABLE_IR_CONF" == "true" ]]; then
    legacy_ir_rule="ACTION==\"bind|add\",SUBSYSTEM==\"usb\",KERNEL==\"$IR_INTERFACE\",DRIVER==\"uvcvideo\",RUN+=\"/usr/local/libexec/zenbook-webcam-control unbind-ir\""

    if sudo test -e "$IR_RULE" &&
       ! sudo grep -qF '# Managed by zenbook-webcam installer' "$IR_RULE" &&
       ! sudo grep -Fxq "$legacy_ir_rule" "$IR_RULE"; then
        echo "Refusing to overwrite an unrelated udev rule: $IR_RULE" >&2
        exit 1
    fi
fi

if sudo test -e "$RESTORE_RULE" &&
   ! sudo grep -qF '# Managed by zenbook-webcam installer' "$RESTORE_RULE"; then
    echo "Refusing to overwrite an unrelated udev rule: $RESTORE_RULE" >&2
    exit 1
fi

echo "Selected webcam: $BUS_ID"
if [[ -n "$IR_INTERFACE" ]]; then
    echo "Selected IR interface: $IR_INTERFACE"
fi

echo "Installing system files..."

sudo install -o root -g root -D -m 0755 \
    "$TOGGLE_SRC" /usr/local/bin/zenbook-webcam-toggle
sudo install -o root -g root -D -m 0755 \
    "$CONTROL_SRC" /usr/local/libexec/zenbook-webcam-control
sudo install -o root -g root -D -m 0644 \
    "$COMPLETION_SRC" /etc/bash_completion.d/zenbook-webcam-toggle

{
    printf 'BUS_ID="%s"\n' "$BUS_ID"
    if [[ -n "$IR_INTERFACE" ]]; then
        printf 'IR_INTERFACE="%s"\n' "$IR_INTERFACE"
    fi
    printf 'DISABLE_IR="%s"\n' "$DISABLE_IR_CONF"
} | sudo tee /etc/zenbook-webcam.conf >/dev/null

sudo chown root:root /etc/zenbook-webcam.conf
sudo chmod 0644 /etc/zenbook-webcam.conf

sudo install -d -o root -g root -m 0755 /etc/sudoers.d
sudoers_stage="$(sudo mktemp /etc/sudoers.d/zenbook-webcam-toggle.XXXXXX)"
trap 'sudo rm -f -- "$sudoers_stage"' EXIT

printf '%s ALL=(root) NOPASSWD: /usr/local/libexec/zenbook-webcam-control toggle, /usr/local/libexec/zenbook-webcam-control status\n' \
    "$TARGET_USER" | sudo tee "$sudoers_stage" >/dev/null
sudo chown root:root "$sudoers_stage"
sudo chmod 0440 "$sudoers_stage"

if ! sudo visudo -cf "$sudoers_stage"; then
    echo "Invalid sudoers rule; installation stopped." >&2
    exit 1
fi

sudo mv -f "$sudoers_stage" /etc/sudoers.d/zenbook-webcam-toggle
trap - EXIT
sudo visudo -c >/dev/null

printf '%s\n' "$TARGET_USER" |
    sudo tee /var/lib/zenbook-webcam-installed-user >/dev/null
sudo chown root:root /var/lib/zenbook-webcam-installed-user
sudo chmod 0600 /var/lib/zenbook-webcam-installed-user

sudo install -o root -g root -D -m 0644 \
    "$SERVICE_SRC" /etc/systemd/system/webcam-persist.service
sudo install -o root -g root -D -m 0644 \
    "$EVENT_SERVICE_SRC" /etc/systemd/system/webcam-event-restore.service

printf '# Managed by zenbook-webcam installer\nACTION=="add", SUBSYSTEM=="usb", KERNEL=="%s", TAG+="systemd", ENV{SYSTEMD_WANTS}+="webcam-event-restore.service"\n' \
    "$BUS_ID" | sudo tee "$RESTORE_RULE" >/dev/null
sudo chown root:root "$RESTORE_RULE"
sudo chmod 0644 "$RESTORE_RULE"

if [[ "$DISABLE_IR_CONF" == "true" ]]; then
    {
        printf '# Managed by zenbook-webcam installer\n'
        printf 'ACTION=="add|bind", SUBSYSTEM=="usb", KERNEL=="%s", DRIVER=="uvcvideo", RUN+="/usr/local/libexec/zenbook-webcam-control unbind-ir"\n' \
            "$IR_INTERFACE"
    } | sudo tee "$IR_RULE" >/dev/null

    sudo chown root:root "$IR_RULE"
    sudo chmod 0644 "$IR_RULE"
elif sudo grep -qF '# Managed by zenbook-webcam installer' "$IR_RULE" 2>/dev/null; then
    sudo rm -f "$IR_RULE"
fi

sudo systemctl daemon-reload
sudo systemctl enable webcam-persist.service >/dev/null
sudo udevadm control --reload-rules

if [[ "$DISABLE_IR_CONF" == "true" ]]; then
    sudo /usr/local/libexec/zenbook-webcam-control unbind-ir
fi

if command -v kwriteconfig6 >/dev/null 2>&1; then
    mkdir -p "$HOME/.local/share/applications"
    cat > "$HOME/.local/share/applications/zenbook-webcam-toggle.desktop" <<'EOF'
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
