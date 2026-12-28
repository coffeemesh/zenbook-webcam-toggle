ASUS ZenBook Webcam Toggle (Linux / KDE Plasma)

A lightweight utility to enable the dedicated webcam toggle key on ASUS ZenBook laptops under Linux.
On many ZenBook models, the hardware camera key sends a WebCam keycode that isn't bound to any action out of the box. This tool binds/unbinds the internal USB webcam driver at the kernel level, persists the camera's enabled/disabled state across reboots and suspend/resume cycles, and optionally keeps the secondary IR (Windows Hello) camera interface disabled.

Features

- Hardware-Level Toggle: Binds and unbinds the webcam USB device via /sys/bus/usb/drivers/usb rather than just muting video streams.
- State Persistence: Automatically restores your last chosen camera state (enabled or disabled) on cold boot, reboot, and sleep/wake via systemd and udev.
- Optional IR Camera Suppression: Automatically unbinds the infrared (IR) uvcvideo interface when the camera is active, preventing apps from accidentally defaulting to the grainy IR sensor.
- Desktop Integration: Registers a global KDE Plasma shortcut (WebCam) and sends desktop OSD notifications on toggle.
- Least-Privilege Execution: Uses a scoped sudoers rule allowing only the installing user to invoke the toggle action without a password prompt.

Requirements

- Linux with systemd and udev (tested on Fedora KDE Plasma)
- bash, sudo, flock (util-linux)
- Optional: kwriteconfig6 (for automatic KDE shortcut registration) and notify-send (libnotify, for OSD notifications)


Installation

Clone the repository and run ```install.sh``` as your normal user (do not run with sudo; the script will prompt for sudo when installing system files):
```git clone https://github.com/coffeemesh/zenbook-webcam-toggle.git```
```cd zenbook-webcam-toggle```
```chmod +x install.sh uninstall.sh```
```./install.sh```

During installation, the script will:
1. Auto-detect your internal webcam's USB Bus ID (e.g., 1-3) and ask you to confirm.
2. Detect any associated IR camera interface (e.g., 1-3:1.2) and ask if you want it kept disabled.
3. Install the helper scripts, systemd services, udev rules, and a restricted sudoers rule.
4. Bind the WebCam hardware key in KDE Plasma (kglobalshortcutsrc).

Usage

- Keyboard Shortcut: Press the dedicated Webcam key on your ZenBook keyboard. You should see a desktop notification indicating whether the camera is enabled or disabled.
- Manual Toggle (CLI):
```zenbook-webcam-toggle```

- Check Current State:
```cat /var/lib/zenbook-webcam-state```


Configuration

Settings are stored in /etc/zenbook-webcam.conf:
ini
BUS_ID="1-3"
IR_INTERFACE="1-3:1.2"
DISABLE_IR="true"

Note: If a BIOS update or hardware change alters your internal USB bus topology, simply re-run ./install.sh to update BUS_ID.

Uninstallation

Run uninstall.sh as your normal user to re-enable the webcam, remove all system files, rules, services, and clean up the KDE shortcut:
```./uninstall.sh```
