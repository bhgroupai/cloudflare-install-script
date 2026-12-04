#!/bin/bash
set -e

echo "------------------------------------------------"
echo "RustDesk + Headless Virtual Display Installer"
echo "------------------------------------------------"

# 1. Verify Admin Access
sudo -v || { echo "Admin access is required. Exiting."; exit 1; }

# 2. Prompt for Permanent RustDesk Password
while true; do
    read -s -p "Enter permanent RustDesk password: " RUSTDESK_PASS
    echo ""
    if [ -z "$RUSTDESK_PASS" ]; then
        echo "Password cannot be empty. Please try again."
        continue
    fi
    read -s -p "Confirm permanent RustDesk password: " RUSTDESK_PASS_CONFIRM
    echo ""
    if [ "$RUSTDESK_PASS" != "$RUSTDESK_PASS_CONFIRM" ]; then
        echo "Passwords do not match. Please try again."
        continue
    fi
    break
done

# 3. Ensure Desktop / Display Manager & X11 (No Wayland)
echo "------------------------------------------------"
echo "Configuring Virtual Display (Headless X11)..."
echo "------------------------------------------------"
sudo apt update
sudo apt install -y curl wget xserver-xorg-video-dummy

# The virtual monitor is an X11 screen, so the login screen must run on X11.
# GNOME 49+ (Ubuntu 26.04) has no X11 session at all: GDM ignores WaylandEnable=false
# and keeps using Wayland, so the dummy screen is never used. Use LightDM + XFCE there.
SWITCHED_DM=""
if ! dpkg -l | grep -qE "^ii +(gdm3|lightdm|sddm) "; then
    echo "No display manager detected (likely Ubuntu Server). Installing lightweight XFCE + LightDM..."
    NEED_X11_DM=1
elif dpkg -l | grep -qE "^ii +gdm3 " && ! ls /usr/share/xsessions/{ubuntu,gnome}*.desktop >/dev/null 2>&1; then
    echo "GDM here has no X11 session (GNOME 49+). Switching to XFCE + LightDM (X11)..."
    NEED_X11_DM=1
fi
if [ -n "$NEED_X11_DM" ]; then
    echo "lightdm shared/default-x-display-manager select lightdm" | sudo debconf-set-selections
    sudo DEBIAN_FRONTEND=noninteractive apt install -y xfce4 lightdm lightdm-gtk-greeter
    echo /usr/sbin/lightdm | sudo tee /etc/X11/default-display-manager > /dev/null
    if systemctl is-enabled gdm3 >/dev/null 2>&1; then
        sudo systemctl disable gdm3
        SWITCHED_DM=1
    fi
    sudo systemctl enable -f lightdm
    # LightDM's Ubuntu defaults (and the user's last session) start GNOME, which on
    # GNOME 49+ is Wayland-only and asks to pick a screen. Always log in to XFCE (X11).
    sudo mkdir -p /etc/lightdm/lightdm.conf.d
    printf '[Seat:*]\nuser-session=xfce\n' | sudo tee /etc/lightdm/lightdm.conf.d/50-headless-x11.conf > /dev/null
    for U in $(awk -F: '$3>=1000 && $3<60000 {print $1}' /etc/passwd); do
        sudo mkdir -p /var/lib/AccountsService/users
        if sudo test -f "/var/lib/AccountsService/users/$U"; then
            sudo sed -i -e '/^Session=/d' -e '/^XSession=/d' -e '/^\[User\]/a Session=xfce\nXSession=xfce' "/var/lib/AccountsService/users/$U"
        else
            printf '[User]\nSession=xfce\nXSession=xfce\n' | sudo tee "/var/lib/AccountsService/users/$U" > /dev/null
        fi
    done
fi

if [ -f /etc/gdm3/custom.conf ]; then
    echo "Disabling Wayland in /etc/gdm3/custom.conf..."
    if grep -qE '^#?WaylandEnable=' /etc/gdm3/custom.conf; then
        sudo sed -i 's/^#\?WaylandEnable=.*/WaylandEnable=false/' /etc/gdm3/custom.conf
    else
        # Some custom.conf files have no WaylandEnable line at all; add it under [daemon].
        sudo sed -i '/^\[daemon\]/a WaylandEnable=false' /etc/gdm3/custom.conf
    fi
fi

# 4. Create Virtual Monitor Configuration (1920x1080)
sudo mkdir -p /etc/X11/xorg.conf.d
sudo tee /etc/X11/xorg.conf.d/10-headless.conf > /dev/null <<'EOF'
Section "Device"
    Identifier "DummyDevice"
    Driver "dummy"
    VideoRam 256000
EndSection

Section "Monitor"
    Identifier "DummyMonitor"
    HorizSync 28.0-80.0
    VertRefresh 48.0-75.0
    Modeline "1920x1080_60.00" 173.00 1920 2048 2248 2576 1080 1083 1088 1120 -hsync +vsync
EndSection

Section "Screen"
    Identifier "DummyScreen"
    Device "DummyDevice"
    Monitor "DummyMonitor"
    DefaultDepth 24
    SubSection "Display"
        Depth 24
        Modes "1920x1080_60.00"
    EndSubSection
EndSection
EOF

# 5. Detect Architecture and Install Latest RustDesk .deb
echo "------------------------------------------------"
echo "Installing RustDesk..."
echo "------------------------------------------------"
ARCH=$(uname -m)
if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
    ASSET_PATTERN="aarch64\.deb"
    LOCAL_DEB="rustdesk-aarch64.deb"
else
    ASSET_PATTERN="x86_64\.deb"
    LOCAL_DEB="rustdesk-x86_64.deb"
fi

# A package copied next to this script (e.g. from a faster machine) is used instead of downloading.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/$LOCAL_DEB" ]; then
    echo "Using local $SCRIPT_DIR/$LOCAL_DEB"
    sudo apt install -y "$SCRIPT_DIR/$LOCAL_DEB"
else
# Find the latest tag from the github.com redirect, not the API: the API allows only
# 60 requests/hour per IP, and servers behind a shared ISP IP hit that limit.
TAG=$(curl -sI -o /dev/null -w '%{redirect_url}' https://github.com/rustdesk/rustdesk/releases/latest \
    | sed -n 's#.*/tag/##p' | tr -d '\r')
if [ -n "$TAG" ]; then
    RUSTDESK_URL="https://github.com/rustdesk/rustdesk/releases/download/${TAG}/rustdesk-${TAG}-${ASSET_PATTERN//\\/}"
else
    RUSTDESK_URL=$(curl -s https://api.github.com/repos/rustdesk/rustdesk/releases/latest \
        | grep -Eo "https://[^\"]+${ASSET_PATTERN}" \
        | head -n 1)
fi

if [ -z "$RUSTDESK_URL" ]; then
    echo "Failed to find RustDesk .deb download URL for architecture: $ARCH"
    exit 1
fi

echo "Downloading $RUSTDESK_URL..."
wget -q --show-progress -O /tmp/rustdesk.deb "$RUSTDESK_URL"
sudo apt install -y /tmp/rustdesk.deb
rm -f /tmp/rustdesk.deb
fi

# 6. Enable Service, Set Permanent Password, and Fetch ID
echo "------------------------------------------------"
echo "Configuring RustDesk Service & Credentials..."
echo "------------------------------------------------"
sudo systemctl enable --now rustdesk

# The service needs a few seconds to open its IPC socket; until then `rustdesk --password`
# fails with "No such file or directory (os error 2)". Retry until it prints "Done!".
PASS_SET=""
for i in $(seq 1 30); do
    if sudo rustdesk --password "$RUSTDESK_PASS" 2>&1 | grep -q "Done!"; then
        PASS_SET=1; break
    fi
    sleep 2
done
RUSTDESK_ID=$(rustdesk --get-id || sudo rustdesk --get-id || true)

echo "------------------------------------------------"
echo "RUSTDESK HEADLESS SETUP COMPLETE"
echo "------------------------------------------------"
echo "RustDesk ID: ${RUSTDESK_ID:-'(run: rustdesk --get-id after reboot)'}"
if [ -n "$PASS_SET" ]; then
    echo "Permanent password has been set."
else
    echo "WARNING: permanent password was NOT set (RustDesk service never answered)."
    echo "  Set it later with: sudo rustdesk --password '<password>'"
fi
echo ""
echo "IMPORTANT: Reboot to activate the X11 virtual display:"
echo "  sudo reboot"
if [ -n "$SWITCHED_DM" ]; then
    echo "Or, without a reboot (services keep running):"
    echo "  sudo systemctl stop gdm3 && sudo systemctl start lightdm"
else
    echo "Or, without a reboot (services keep running):"
    echo "  sudo systemctl restart display-manager"
fi
echo ""
echo "Note: If you later attach a physical monitor, remove or rename:"
echo "  /etc/X11/xorg.conf.d/10-headless.conf"
echo "------------------------------------------------"
