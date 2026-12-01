#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "------------------------------------------------"
echo "Cloudflared Auto-Installer with SSH Check"
echo "------------------------------------------------"

# 1. Verify Admin Access
sudo -v || { echo "Admin access is required. Exiting."; exit 1; }

# 2. Gather Variables Interactively
# Answers can be passed as arguments so it runs without prompts:
#   ./setup_cloudflared.sh <tunnel-name> <hostname> <ssh-user> <nickname> <y|n>
# Any argument left out is asked for interactively.
TUNNEL_NAME="$1"; HOST_NAME="$2"; SSH_USER="$3"; NICKNAME="$4"; INSTALL_RUSTDESK="$5"
[ -n "$TUNNEL_NAME" ] || read -p "Enter Tunnel Name (e.g., my-tunnel): " TUNNEL_NAME
[ -n "$HOST_NAME" ] || read -p "Enter Full Hostname (e.g., ssh10.medikai.uz): " HOST_NAME
[ -n "$SSH_USER" ] || read -p "Enter SSH User on server (e.g., pi): " SSH_USER
[ -n "$NICKNAME" ] || read -p "Enter a Nickname for local SSH config (e.g., trash): " NICKNAME
[ -n "$INSTALL_RUSTDESK" ] || read -p "Also install RustDesk with headless virtual display? (y/N): " INSTALL_RUSTDESK

# 3. Check and Install OpenSSH Server
echo "------------------------------------------------"
echo "Checking OpenSSH Server status..."
echo "------------------------------------------------"
if ! command -v sshd > /dev/null 2>&1; then
    echo "OpenSSH server is not installed. Installing now..."
    sudo apt update
    sudo apt install -y openssh-server
else
    echo "OpenSSH server is already installed."
fi

# Ensure the SSH service is running so the tunnel has something to connect to
sudo systemctl start ssh || sudo systemctl start sshd
sudo systemctl enable ssh || sudo systemctl enable sshd

# 4. Detect Architecture and Install Cloudflared
echo "------------------------------------------------"
echo "Installing Cloudflared"
echo "------------------------------------------------"
if ! command -v cloudflared > /dev/null 2>&1; then
    ARCH=$(uname -m)
    if [[ "$ARCH" == "aarch64" || "$ARCH" == "arm64" ]]; then
        DEB_FILE="cloudflared-linux-arm64.deb"
    else
        DEB_FILE="cloudflared-linux-amd64.deb"
    fi

    # A package copied next to this script (e.g. from a faster machine) is used instead of downloading.
    if [ -f "$SCRIPT_DIR/$DEB_FILE" ]; then
        echo "Detected architecture: $ARCH. Using local $SCRIPT_DIR/$DEB_FILE"
        sudo dpkg -i "$SCRIPT_DIR/$DEB_FILE"
    else
        echo "Detected architecture: $ARCH. Downloading $DEB_FILE..."
        TMP_DEB="$(mktemp -d)/$DEB_FILE"
        wget -q --show-progress -O "$TMP_DEB" "https://github.com/cloudflare/cloudflared/releases/latest/download/$DEB_FILE"
        sudo dpkg -i "$TMP_DEB"
        rm -f "$TMP_DEB"
    fi
else
    echo "Cloudflared is already installed: $(cloudflared --version)"
fi

# 5. Tunnel Authentication and Creation
echo "------------------------------------------------"
echo "Authenticating and Creating Tunnel"
echo "------------------------------------------------"
if [ ! -f "$HOME/.cloudflared/cert.pem" ]; then
    echo "Please follow the link below to login:"
    cloudflared tunnel login
else
    echo "Existing Cloudflare certificate found at $HOME/.cloudflared/cert.pem, skipping login."
fi

echo "Creating tunnel..."
cloudflared tunnel create "$TUNNEL_NAME"

# Get the Tunnel ID automatically
TUNNEL_ID=$(cloudflared tunnel list | grep -w "$TUNNEL_NAME" | awk '{print $1}')
if [ -z "$TUNNEL_ID" ]; then
    echo "Failed to get Tunnel ID. Exiting."
    exit 1
fi

# 6. Create Configuration
echo "------------------------------------------------"
echo "Creating routing configuration..."
echo "------------------------------------------------"
sudo mkdir -p /etc/cloudflared
sudo tee /etc/cloudflared/config.yml > /dev/null <<EOF
tunnel: $TUNNEL_ID
credentials-file: $HOME/.cloudflared/$TUNNEL_ID.json
ingress:
  - hostname: $HOST_NAME
    service: ssh://localhost:22
  - service: http_status:404
EOF

# 7. Route DNS and Start Service
echo "Routing DNS..."
cloudflared tunnel route dns "$TUNNEL_NAME" "$HOST_NAME"

echo "Installing and starting service..."
sudo cloudflared service install
sudo systemctl start cloudflared
sudo systemctl enable cloudflared

# 8. Optional RustDesk + Headless Virtual Display Setup
if [[ "$INSTALL_RUSTDESK" =~ ^[Yy]$ ]]; then
    if [ -f "$SCRIPT_DIR/setup_rustdesk_headless.sh" ]; then
        bash "$SCRIPT_DIR/setup_rustdesk_headless.sh"
    else
        echo "Warning: setup_rustdesk_headless.sh not found in $SCRIPT_DIR. Skipping RustDesk setup."
    fi
fi

echo "------------------------------------------------"
echo "SERVER SETUP COMPLETE"
echo "------------------------------------------------"
echo "To connect via SSH from your LOCAL machine, you have two options:"
echo ""
echo "OPTION 1: Add this exact block to your ~/.ssh/config file:"
echo "------------------------------------------------"
echo "Host $NICKNAME"
echo "  User $SSH_USER"
echo "  ProxyCommand cloudflared access ssh --hostname $HOST_NAME"
echo "------------------------------------------------"
echo "Then connect simply by typing: ssh $NICKNAME"
echo ""
echo "OPTION 2: Run this one-liner directly in your terminal:"
echo "------------------------------------------------"
echo "ssh -o ProxyCommand=\"cloudflared access ssh --hostname $HOST_NAME\" $SSH_USER@$HOST_NAME"
echo "------------------------------------------------"

# 9. Show Status and Logs
sudo systemctl status cloudflared --no-pager
echo "Showing live logs (Press Ctrl+C to exit):"
journalctl -u cloudflared -f
