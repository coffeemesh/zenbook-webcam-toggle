#!/usr/bin/env bash
set -euo pipefail

echo "Uninstalling ZenBook Webcam Toggle..."

# Restore the webcam and IR interface while the helper and config still exist.
if [[ -f /etc/zenbook-webcam.conf ]]; then
    sudo /usr/local/libexec/zenbook-webcam-control bind \
        >/dev/null 2>&1 || true
    sudo /usr/local/libexec/zenbook-webcam-control bind-ir \
        >/dev/null 2>&1 || true
fi

sudo systemctl disable --now webcam-persist.service 2>/dev/null || true

# Remove any legacy group membership recorded by earlier installer versions.
GROUP_NAME="webcam-toggle"
USER_FILE="/var/lib/zenbook-webcam-installed-user"

if [[ -r "$USER_FILE" ]]; then
    INSTALL_USER="$(cat "$USER_FILE")"

    if [[ -n "$INSTALL_USER" ]] &&
       getent passwd "$INSTALL_USER" >/dev/null; then
        sudo gpasswd -d "$INSTALL_USER" "$GROUP_NAME" \
            >/dev/null 2>&1 || true
    fi

    sudo rm -f "$USER_FILE"
fi

# Remove the old group only when no supplementary or primary-group users remain.
if getent group "$GROUP_NAME" >/dev/null; then
    GROUP_GID="$(getent group "$GROUP_NAME" | cut -d: -f3)"
    GROUP_MEMBERS="$(getent group "$GROUP_NAME" | cut -d: -f4)"
    PRIMARY_GROUP_IN_USE=false

    while IFS=: read -r _ _ _ account_gid _; do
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

sudo rm -f /etc/systemd/system/webcam-persist.service
sudo rm -f /etc/udev/rules.d/99-zenbook-disable-ir.rules
sudo rm -f /etc/sudoers.d/zenbook-webcam-toggle
sudo rm -f /etc/sudoers.d/zenbook-webcam-toggle.new
sudo rm -f /usr/local/bin/zenbook-webcam-toggle
sudo rm -f /usr/local/libexec/zenbook-webcam-control
sudo rm -f /etc/zenbook-webcam.conf
sudo rm -f /var/lib/zenbook-webcam-state

rm -f "$HOME/.local/share/applications/zenbook-webcam-toggle.desktop"

sudo systemctl daemon-reload
sudo udevadm control --reload-rules
sudo visudo -c >/dev/null

echo "Uninstalled. If the IR interface could not be rebound, reboot to restore it."
