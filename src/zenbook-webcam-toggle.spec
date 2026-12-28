Name:           zenbook-webcam-toggle
Version:        1.0.0
Release:        1%{?dist}
Summary:        Hardware Fn+F10 webcam toggle and persistence for ASUS ZenBooks on Fedora

License:        MIT
URL:            https://github.com/coffeemesh/zenbook-webcam-toggle
Source0:        %{url}/archive/refs/tags/v%{version}.tar.gz

BuildArch:      noarch
Requires:       bash
Requires:       coreutils
Requires:       libnotify
Requires:       sudo
Requires:       systemd
Requires(pre):  shadow-utils

%description
Provides a clean USB bus-level toggle for the Fn+F10 (WebCam) hotkey on ASUS
ZenBook laptops running Fedora Linux (especially KDE Plasma on Wayland).
Includes desktop notifications, reboot state persistence via systemd, and
automatic detection of internal UVC webcams.

%prep
%autosetup

%build
# No compilation required (shell scripts and systemd unit)

%install
# 1. Install main toggle binary to /usr/bin
install -Dm0755 src/zenbook-webcam-toggle %{buildroot}%{_bindir}/zenbook-webcam-toggle
install -Dm0755 src/zenbook-webcam-control %{buildroot}/usr/local/libexec/zenbook-webcam-control

# 2. Install systemd persistence service
install -Dm0644 src/webcam-persist.service %{buildroot}%{_unitdir}/webcam-persist.service

# 3. Install strict sudoers drop-in (0440 permissions)
mkdir -p %{buildroot}%{_sysconfdir}/sudoers.d
cat << 'EOF' > %{buildroot}%{_sysconfdir}/sudoers.d/zenbook-webcam-toggle
%%webcam-toggle ALL=(root) NOPASSWD: /usr/local/libexec/zenbook-webcam-control bind, /usr/local/libexec/zenbook-webcam-control unbind, /usr/local/libexec/zenbook-webcam-control state enabled, /usr/local/libexec/zenbook-webcam-control state disabled
EOF
chmod 0440 %{buildroot}%{_sysconfdir}/sudoers.d/zenbook-webcam-toggle

# 4. Install system-wide desktop entry for KDE/GNOME shortcut discovery
mkdir -p %{buildroot}%{_datadir}/applications
cat << 'EOF' > %{buildroot}%{_datadir}/applications/zenbook-webcam-toggle.desktop
[Desktop Entry]
Type=Application
Name=Toggle ZenBook Webcam
Comment=Enable or disable the internal webcam via USB bus unbinding
Exec=%{_bindir}/zenbook-webcam-toggle
Icon=camera-web
NoDisplay=true
EOF

# 5. Create placeholder config & state files owned by RPM
mkdir -p %{buildroot}%{_sysconfdir}
touch %{buildroot}%{_sysconfdir}/zenbook-webcam.conf
mkdir -p %{buildroot}%{_sharedstatedir}
touch %{buildroot}%{_sharedstatedir}/zenbook-webcam-state

%pre
# Ensure the dedicated webcam-toggle group exists before install
getent group webcam-toggle >/dev/null || groupadd -r webcam-toggle

%post
# Optionally add the RPM invoking user (via sudo) to the dedicated group.
if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != "root" ] && getent passwd "$SUDO_USER" >/dev/null; then
    usermod -aG webcam-toggle "$SUDO_USER"
fi

# Auto-detect USB Bus ID on first install if config is empty
if [ ! -s %{_sysconfdir}/zenbook-webcam.conf ]; then
    BUS_ID=""
    for dev in /sys/bus/usb/devices/*; do
        if [ -f "$dev/product" ] && grep -qiE "UVC|WebCam|Camera" "$dev/product"; then
            BUS_ID=$(basename "$dev")
            break
        fi
    done
    if [ -n "$BUS_ID" ]; then
        echo "BUS_ID=\"$BUS_ID\"" > %{_sysconfdir}/zenbook-webcam.conf
    fi
fi
%systemd_post webcam-persist.service

%preun
%systemd_preun webcam-persist.service
if [ $1 -eq 0 ] && [ -x /usr/local/libexec/zenbook-webcam-control ]; then
    /usr/local/libexec/zenbook-webcam-control bind 2>/dev/null || :
fi

%postun
%systemd_postun_with_restart webcam-persist.service

%files
%license LICENSE
%doc README.md
%{_bindir}/zenbook-webcam-toggle
/usr/local/libexec/zenbook-webcam-control
%{_unitdir}/webcam-persist.service
%attr(0440,root,root) %config(noreplace) %{_sysconfdir}/sudoers.d/zenbook-webcam-toggle
%config(noreplace) %{_sysconfdir}/zenbook-webcam.conf
%ghost %{_sharedstatedir}/zenbook-webcam-state
%{_datadir}/applications/zenbook-webcam-toggle.desktop

%changelog
* Mon Dec 28 2026 Taylan <taylandogan97+contact@posteo.de> - 1.0.0-1
- Initial RPM package for Fedora
