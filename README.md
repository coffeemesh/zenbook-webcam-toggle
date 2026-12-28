ASUS ZenBook Webcam Toggle for Fedora & KDE Plasma



A lightweight, secure utility that makes the dedicated Fn + F10 (WebCam) hardware hotkey work natively on ASUS ZenBook laptops running Fedora KDE Plasma (Wayland).
On many ASUS laptops (such as the ZenBook UM325 / UX325 series), pressing Fn + F10 sends an ACPI/WMI WebCam keycode that Linux detects, but no desktop daemon acts on it by default. Simply unloading uvcvideo also fails whenever a browser, PipeWire, or Kamoso is holding the video node open.
This project solves that cleanly at the USB bus level.

Features

• Instant Hardware Toggle (Fn + F10): Unbinds and re-binds the internal camera USB device directly via /sys/bus/usb/drivers/usb/, disconnecting the camera immediately—even if Kamoso, OBS, or a browser tab is actively using it.
• Native KDE Plasma Notifications: Displays OSD notifications (Camera Disabled / Camera Enabled) when toggled.
• Reboot Persistence: Saves the last toggle state to /var/lib/zenbook-webcam-state and restores it automatically at startup via systemd.
• Windows Hello IR Isolation (Optional): Automatically detects and disables the secondary infrared (IR) sensor via udev so apps only list your main HD webcam, while keeping Fn + F10 working for the RGB camera.
• Auto-Configuration: Automatically detects your camera's USB Bus ID and binds the WebCam shortcut in KDE Plasma 6 (kwriteconfig6).
• Least-Privilege Security: Uses a dedicated webcam-toggle group with exact sudoers commands for a root-owned control helper.

Tested Hardware & OS

• Laptop: ASUS ZenBook UX325SA / UM325SA (Azurewave USB2.0 HD UVC + IR WebCam)
• OS: Fedora Linux (KDE Plasma Spin, Wayland)
• Should work out of the box on most ASUS laptops using asus-nb-wmi and internal UVC webcams.

## Compatibility

This repository is designed primarily for Fedora Linux with KDE Plasma. The implementation relies on Fedora-style RPM packaging and standard Fedora/KDE commands such as `kwriteconfig6`, `systemctl`, `udevadm`, and `/sys/bus/usb/drivers/usb`.

Ubuntu and other Debian-based distributions are not supported targets. They generally use a different package format and may not install or configure the included files as written. The Ubuntu runner in `.github/workflows/validate.yml` is used only to validate shell syntax and ShellCheck rules; it does not indicate Ubuntu support.

Installation

1. Clone this repository:bash
git clone https://github.com/coffeemesh/zenbook-webcam-toggle.git
cd zenbook-webcam-toggle
2. Run the interactive installer as your regular user (do not run with sudo; the script will ask for sudo when needed):bash
chmod +x install.sh uninstall.sh
./install.sh
3. Log out and log back in once so your user session picks up the new webcam-toggle group membership.
4. Press Fn + F10 (or F10 if Fn Lock is active) to toggle your webcam.

Uninstallation

To cleanly remove all scripts, udev rules, systemd units, and sudoers entries—and re-enable the webcam if it is currently disabled:
bash
./uninstall.sh

How It Works & Security Model

1. USB Bus Binding (/usr/local/bin/zenbook-webcam-toggle):
Requests a fixed bind or unbind action from a root-owned helper.
2. Scoped sudoers Rule (/etc/sudoers.d/zenbook-webcam-toggle):
Members of the webcam-toggle group may run only explicit bind, unbind, and state actions for /usr/local/libexec/zenbook-webcam-control.
The helper reads the root-owned /etc/zenbook-webcam.conf, validates USB IDs, and performs the sysfs writes. No shell interpreters or arbitrary file-writing tools are permitted.
3. Boot Persistence (webcam-persist.service):
A oneshot systemd unit checks /var/lib/zenbook-webcam-state at multi-user.target and unbinds the USB device if the camera was left disabled.
4. IR Camera Block (/etc/udev/rules.d/99-zenbook-disable-ir.rules):
If enabled during setup, unbinds uvcvideo from the specific IR USB interface (e.g., 1-3:1.2) whenever the USB device binds.

Troubleshooting

• Fn + F10 asks for a password or does nothing:
Make sure you logged out and back in after running ./install.sh so groups includes webcam-toggle.
• Shortcut wasn't bound automatically (GNOME or older Plasma):
Open your desktop environment's Keyboard Shortcuts settings and bind the WebCam key (Fn + F10) to /usr/local/bin/zenbook-webcam-toggle.
• Wrong USB device detected:
Check your camera's bus ID with lsusb -t or grep -i "UVC" /sys/bus/usb/devices/*/product, update BUS_ID in /etc/zenbook-webcam.conf, and restart webcam-persist.service.

License

This project is licensed under the MIT License.