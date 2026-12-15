# Agent Instructions

When asked to connect to a new server (IP, username, password) and install this project:

1. **Always copy the local SSH public key first** (`~/.ssh/id_ed25519.pub`) to the target server using `ssh-copy-id` so passwordless SSH is configured without the user having to ask:
   ```bash
   ssh-copy-id -o StrictHostKeyChecking=accept-new -i ~/.ssh/id_ed25519.pub <user>@<ip>
   ```
2. **Copy the Cloudflare certificate from the local Mac**: `~/.cloudflared/cert-sanjarbek17.pem` → `~/.cloudflared/cert.pem` on the remote server (`chmod 700 ~/.cloudflared && chmod 600 ~/.cloudflared/cert.pem`), so `setup_cloudflared.sh` does not prompt for browser authorization.
   - **SSH tunnel hostnames always use the `sanjarbek17.uz` domain.** Never use `bhgroup.uz` for SSH, and don't ask which domain.
3. **Copy the project scripts (and any cached `.deb` packages)** (`setup_cloudflared.sh`, `setup_rustdesk_headless.sh`, and `cloudflared-linux-*.deb` if present in the repo root) to `~/cloudflare-install-script/` on the remote server and `chmod +x` the `.sh` scripts. `setup_cloudflared.sh` automatically uses a local `cloudflared-linux-*.deb` next to it instead of downloading from GitHub.
4. **Run `setup_cloudflared.sh` yourself, with every answer passed as an argument.** Don't make the user type the tunnel name, hostname, user, nickname or `y`. Decide them yourself, then start it in a new Terminal panel tab (`run_in_terminal`, needs a TTY for sudo):
   ```bash
   ssh -t <user>@<ip> 'cd ~/cloudflare-install-script && ./setup_cloudflared.sh <tunnel> <hostname> <user> <nickname> y'
   ```
   - Default names: tunnel = nickname = short server name, hostname = `<name>.sanjarbek17.uz`.
   - The only things the user types are the **sudo password** and the **RustDesk password** (twice), because the agent may not type passwords. Before starting, tell the user exactly that, and which password to use.
   - Never reuse a terminal tab the user has typed in. Open a new one.
5. **RustDesk permanent password**: Use the target server's user password as the permanent RustDesk password by default unless the user specifies a different one.
6. **Update `~/.ssh/config`** on the local machine with the new `Host <nickname>` entry once the tunnel is up.
7. **Write the server into the servers docs** (use the `servers-docs` skill) without being asked, once the tunnel works:
   - Probe the server live first. Check **all** disks with `lsblk` (not just `df -h /`), so a second disk isn't missed.
   - Create `<Name> Server/<Name>-Server-CONNECTION.md` in the right group folder (Madaniyat servers go in `Servers/Madaniyat Servers/`), in the format the skill describes. Include the passwords, the tunnel name and ID, and the RustDesk ID.
   - Add the server to `STATUS.md`, to both tunnel tables in `DNS-and-Cloudflare-Tunnels.md`, and to the skill's folder tree and "The servers" table.
   - If a disk is blank (no partition), tell the user and offer to format and mount it at `/mnt/hdd` (fstab by UUID with `nofail`).
