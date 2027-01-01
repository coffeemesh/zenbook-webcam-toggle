#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Please run this script as your normal user (not with sudo)." >&2
    exit 1
fi

echo "Uninstalling ZenBook Webcam Toggle..."

USER_FILE="/var/lib/zenbook-webcam-installed-user"
IR_RULE="/etc/udev/rules.d/99-zenbook-disable-ir.rules"
RESTORE_RULE="/etc/udev/rules.d/99-zenbook-webcam-restore.rules"
COMPLETION_FILE="/etc/bash_completion.d/zenbook-webcam-toggle"

INSTALL_USER=""
if sudo test -r "$USER_FILE"; then
    INSTALL_USER="$(sudo cat "$USER_FILE")"
fi

# Restore the webcam and IR interface while the helper and config still exist.
if [[ -f /etc/zenbook-webcam.conf ]]; then
    sudo /usr/local/libexec/zenbook-webcam-control bind \
        >/dev/null 2>&1 || true
    sudo /usr/local/libexec/zenbook-webcam-control bind-ir \
        >/dev/null 2>&1 || true
fi

sudo systemctl disable --now webcam-persist.service \
    2>/dev/null || true
sudo systemctl disable --now webcam-event-restore.service \
    2>/dev/null || true

# Remove the desktop shortcut and KDE global shortcut from the installing account.
if [[ -n "$INSTALL_USER" ]] &&
   getent passwd "$INSTALL_USER" >/dev/null; then
    TARGET_HOME="$(getent passwd "$INSTALL_USER" | cut -d: -f6)"
    if [[ -n "$TARGET_HOME" ]]; then
        sudo rm -f -- \
            "$TARGET_HOME/.local/share/applications/zenbook-webcam-toggle.desktop"

        if command -v kwriteconfig6 >/dev/null 2>&1; then
            sudo -u "$INSTALL_USER" kwriteconfig6 \
                --file "$TARGET_HOME/.config/kglobalshortcutsrc" \
                --group services \
                --group zenbook-webcam-toggle.desktop \
                --key _launch \
                --delete 2>/dev/null || true
        fi
    fi
fi

# Remove any legacy group membership recorded by earlier installer versions.
GROUP_NAME="webcam-toggle"

if [[ -n "$INSTALL_USER" ]] &&
   getent passwd "$INSTALL_USER" >/dev/null &&
   getent group "$GROUP_NAME" >/dev/null; then
    sudo gpasswd -d "$INSTALL_USER" "$GROUP_NAME" \
        >/dev/null 2>&1 || true
fi

# Remove the legacy group only when no users still use it.
if getent group "$GROUP_NAME" >/dev/null; then
    GROUP_GID="$(getent group "$GROUP_NAME" | cut -d: -f3)"
    GROUP_MEMBERS="$(getent group "$GROUP_NAME" | cut -d: -f4)"
    PRIMARY_GROUP_IN_USE=false

    while IFS=: read -r _ _ account_gid _; do
        if [[ "$account_gid" == "$GROUP_GID" ]]; then
            PRIMARY_GROUP_IN_USE=true
            break
        fi
    done < <(getent passwd)

    if [[ -z "$GROUP_MEMBERS" && "$PRIMARY_GROUP_IN_USE" == false ]]; then
        sudo groupdel "$GROUP_NAME"
    else
        echo "Keeping legacy group $GROUP_NAME because other accounts still use it."
    fi
fi

# Remove this application's udev rules. Also recognize the exact unmarked
# IR rule emitted by the older installer.
if sudo grep -qF '# Managed by zenbook-webcam installer' "$RESTORE_RULE" \
    2>/dev/null; then
    sudo rm -f "$RESTORE_RULE"
fi

if sudo grep -qF '# Managed by zenbook-webcam installer' "$IR_RULE" \
    2>/dev/null; then
    sudo rm -f "$IR_RULE"
elif [[ -n "$INSTALL_USER" ]] && [[ -f /etc/zenbook-webcam.conf ]]; then
    IR_INTERFACE="$(
        sudo sed -n 's/^[[:space:]]*IR_INTERFACE="\([^"]*\)".*/\1/p' \
            /etc/zenbook-webcam.conf | head -n 1
    )"

    if [[ -n "$IR_INTERFACE" ]]; then
        legacy_ir_rule="ACTION==\"bind|add\",SUBSYSTEM==\"usb\",KERNEL==\"$IR_INTERFACE\",DRIVER==\"uvcvideo\",RUN+=\"/usr/local/libexec/zenbook-webcam-control unbind-ir\""
        if sudo grep -Fxq "$legacy_ir_rule" "$IR_RULE" 2>/dev/null; then
            sudo rm -f "$IR_RULE"
        fi
    fi
fi

sudo rm -f /etc/systemd/system/webcam-persist.service
sudo rm -f /etc/systemd/system/webcam-event-restore.service
sudo rm -f /etc/sudoers.d/zenbook-webcam-toggle
sudo rm -f /etc/sudoers.d/zenbook-webcam-toggle.new
sudo rm -f /usr/local/bin/zenbook-webcam-toggle
sudo rm -f /usr/local/libexec/zenbook-webcam-control
sudo rm -f "$COMPLETION_FILE"
sudo rm -f /etc/zenbook-webcam.conf
sudo rm -f /var/lib/zenbook-webcam-state
sudo rm -f "$USER_FILE"

sudo systemctl daemon-reload
sudo udevadm control --reload-rules
sudo visudo -c >/dev/null

echo "Uninstalled. If the IR interface could not be rebound, reboot to restore it."
