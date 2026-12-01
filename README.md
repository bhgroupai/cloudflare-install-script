# Cloudflared Tunnel & Headless RustDesk Setup

Interactive Bash scripts to install and configure a **Cloudflare Tunnel (`cloudflared`)** for SSH access and optionally **RustDesk** with a **virtual display (headless X11)** for remote desktop access without a physical monitor.

Scripts:
- `setup_cloudflared.sh` — Installs OpenSSH + `cloudflared`, creates/routes a Cloudflare Tunnel for SSH, and optionally runs `setup_rustdesk_headless.sh`.
- `setup_rustdesk_headless.sh` — Standalone script to configure a `1920x1080` virtual X11 display (`xserver-xorg-video-dummy`), install the latest RustDesk `.deb`, set a permanent password, and print the RustDesk ID.

## What the scripts do

### `setup_cloudflared.sh`
1. Verifies `sudo` access.
2. Prompts for tunnel name, hostname, SSH user, local SSH config nickname, and whether to also install RustDesk.
3. Ensures `openssh-server` is installed and running.
4. Downloads and installs `cloudflared` (`amd64` or `arm64`).
5. Runs `cloudflared tunnel login` and creates the tunnel.
6. Writes `/etc/cloudflared/config.yml` with SSH ingress (`ssh://localhost:22`).
7. Routes DNS and enables the `cloudflared` systemd service.
8. Optionally invokes `setup_rustdesk_headless.sh`.

### `setup_rustdesk_headless.sh`
1. Prompts for and confirms a permanent RustDesk password.
2. Installs `xserver-xorg-video-dummy` (and lightweight `xfce4` + `lightdm` if no display manager is present).
3. Disables Wayland in `/etc/gdm3/custom.conf` (if `gdm3` is installed) so unattended RustDesk works on X11.
4. Writes `/etc/X11/xorg.conf.d/10-headless.conf` for a `1920x1080` virtual display.
5. Downloads and installs the latest RustDesk `.deb` (`x86_64` or `aarch64`) from GitHub releases.
6. Enables `rustdesk`, sets the permanent password, and prints the **RustDesk ID**.

## Requirements

- Debian/Ubuntu Linux host with `systemd` (`amd64` or `arm64`)
- `sudo` privileges
- Cloudflare account with a domain managed in Cloudflare (for `setup_cloudflared.sh`)

## Usage

### 0. Copy your SSH public key and existing Cloudflare cert (if any) to the server
```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub <user>@<server-ip>
# Optional: reuse your existing Cloudflare cert to skip browser login
ssh <user>@<server-ip> "mkdir -p ~/.cloudflared && chmod 700 ~/.cloudflared"
scp ~/.cloudflared/cert.pem <user>@<server-ip>:~/.cloudflared/cert.pem
```

### Full setup (Cloudflare Tunnel + optional RustDesk)
```bash
chmod +x setup_cloudflared.sh setup_rustdesk_headless.sh
./setup_cloudflared.sh
# or skip the prompts by passing the answers:
./setup_cloudflared.sh <tunnel-name> <hostname> <ssh-user> <nickname> <y|n>
```

### RustDesk + Virtual Display only
```bash
chmod +x setup_rustdesk_headless.sh
./setup_rustdesk_headless.sh
sudo reboot
```

## Connect

### SSH via Cloudflare Access
```bash
ssh -o ProxyCommand="cloudflared access ssh --hostname <HOST_NAME>" <user>@<HOST_NAME>
```

### RustDesk (Headless)
1. Reboot the Ubuntu machine after installation (`sudo reboot`) so the virtual X11 display is active.
2. Open RustDesk on your local machine and connect using the **RustDesk ID** printed at the end of setup and your **permanent password**.
3. If you later plug in a physical monitor, remove or rename the dummy display config:
   ```bash
   sudo mv /etc/X11/xorg.conf.d/10-headless.conf /etc/X11/xorg.conf.d/10-headless.conf.bak
   sudo reboot
   ```

## Service management

```bash
sudo systemctl status cloudflared
sudo journalctl -u cloudflared -f
sudo systemctl status rustdesk
rustdesk --get-id
```
