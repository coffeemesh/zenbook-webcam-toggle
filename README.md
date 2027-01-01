# ASUS ZenBook Webcam Toggle for Linux

A small utility for enabling and disabling the internal USB webcam on ASUS ZenBook laptops running Linux. It can be connected to the laptop’s dedicated WebCam key in KDE Plasma.

The utility unbinds or binds the webcam’s USB device through the Linux kernel. It saves the selected state and restores it during system startup and when the webcam is added to the system. An optional setting can also disable a secondary IR camera interface.

## Features

- **Kernel-level control:** Bind or unbind the webcam’s USB device.
- **Saved preference:** Save the requested state as `enabled` or `disabled`.
- **Automatic restoration:** Restore the saved state at boot and when udev detects the webcam being added.
- **Optional IR interface handling:** Configure the IR camera interface to be unbound.
- **KDE Plasma shortcut:** Register the dedicated `WebCam` key as a global shortcut.
- **Notifications:** Show an on-screen notification when the camera is toggled, when notification support is available.
- **Restricted privilege escalation:** Install a sudoers rule allowing the installing user to run only the utility’s `toggle` and `status` actions without a password.

## Requirements

- Linux with systemd and udev
- Bash
- sudo
- `flock` from util-linux
- KDE Plasma for automatic global-shortcut integration
- Optional: `kwriteconfig6` for registering the KDE shortcut
- Optional: `notify-send` from libnotify for desktop notifications

## Installation

Clone the repository and run the installer as your regular user. Do not run the installer with `sudo`; it will request elevated privileges when needed.

    git clone https://github.com/coffeemesh/zenbook-webcam-toggle.git
    cd zenbook-webcam-toggle
    chmod +x install.sh uninstall.sh
    ./install.sh

During installation, the installer will:

1. Detect the webcam’s USB bus ID and ask you to confirm it.
2. Look for a secondary IR camera interface and ask whether it should be disabled.
3. Install the control utility, user-facing command, configuration, state file setup, systemd units, udev rules, and bash completion.
4. Install a restricted sudoers rule for the installing user.
5. Attempt to register the `WebCam` global shortcut in KDE Plasma when the required KDE tools are available.

Review the detected device IDs before confirming. Device IDs can vary between laptop models and Linux installations.

## Usage

Toggle the webcam:

    zenbook-webcam-toggle

The command toggles the live USB binding and saves the resulting preference.

Check the webcam’s current live status:

    zenbook-webcam-toggle status

Show command help:

    zenbook-webcam-toggle --help

The `status` command reports the webcam’s live kernel binding state:

- `enabled` — the webcam USB device is bound
- `disabled` — the webcam USB device is unbound
- `not present` — the configured USB device is not currently detected

This reports the live device state, not just the saved preference in the state file.

## KDE Plasma shortcut

When KDE shortcut registration is available, the installer binds the dedicated `WebCam` key to the toggle command. Press the key to toggle the webcam. Desktop notifications are shown if `notify-send` is installed and a notification service is available.

If automatic shortcut registration is unavailable, configure a global shortcut in KDE Plasma and assign it to:

    zenbook-webcam-toggle

## Configuration

The configuration file is:

    /etc/zenbook-webcam.conf

Example:

    BUS_ID="1-3"
    IR_INTERFACE="1-3:1.2"
    DISABLE_IR="true"

- `BUS_ID` is the webcam’s USB device ID.
- `IR_INTERFACE` is the USB interface ID for the secondary IR camera, if present.
- `DISABLE_IR` controls whether the IR interface should be disabled.

If your laptop does not have a separate IR camera interface, leave its value as detected or provided by the installer and set `DISABLE_IR` to `false`.

If a BIOS update or hardware change alters the device IDs, run `./install.sh` again to detect and configure them.

## Saved state and automatic restoration

The saved preference is stored in:

    /var/lib/zenbook-webcam-state

It contains either:

    enabled

or:

    disabled

The saved preference is restored by these system components:

- `webcam-persist.service` runs during system startup.
- `webcam-event-restore.service` runs when the udev rule detects the webcam being added.
- `99-zenbook-webcam-restore.rules` requests the event-restore service on the device’s `add` event.

The state file records the preferred state. Use `zenbook-webcam-toggle status` to check the webcam’s live binding.

## Installed components

- `/usr/local/libexec/zenbook-webcam-control` — privileged control helper for binding, unbinding, toggling, checking status, saving state, restoring state, and handling the optional IR interface.
- `/usr/local/bin/zenbook-webcam-toggle` — user-facing command.
- `/etc/zenbook-webcam.conf` — device and IR configuration.
- `/var/lib/zenbook-webcam-state` — saved webcam preference.
- `webcam-persist.service` — restores the saved state at startup.
- `webcam-event-restore.service` — restores the saved state after a webcam-add event.
- `99-zenbook-webcam-restore.rules` — udev rule that triggers event restoration.
- `99-zenbook-disable-ir.rules` — optional udev rule for the IR interface.
- `/etc/bash_completion.d/zenbook-webcam-toggle` — Bash completion.
- A restricted sudoers rule for the installing user’s `toggle` and `status` actions.

## Uninstallation

Run the uninstaller as your regular user:

    ./uninstall.sh

The uninstaller removes the installed utility files, configuration, state, services, udev rules, sudoers rule, and KDE shortcut where applicable. It attempts to leave the webcam enabled.

## Project links

Repository: https://github.com/coffeemesh/zenbook-webcam-toggle

Report an issue: https://github.com/coffeemesh/zenbook-webcam-toggle/issues
