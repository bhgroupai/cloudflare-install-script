# Agent Instructions

When asked to connect to a new server (IP, username, password) and install this project:

1. **Always copy the local SSH public key first** (`~/.ssh/id_ed25519.pub`) to the target server using `ssh-copy-id` so passwordless SSH is configured without the user having to ask:
   ```bash
   ssh-copy-id -o StrictHostKeyChecking=accept-new -i ~/.ssh/id_ed25519.pub <user>@<ip>
   ```
2. **Copy the matching Cloudflare certificate from the local Mac** to `~/.cloudflared/cert.pem` on the remote server (`chmod 700 ~/.cloudflared && chmod 600 ~/.cloudflared/cert.pem`) so `setup_cloudflared.sh` does not prompt for browser authorization:
   - Use `~/.cloudflared/cert-sanjarbek17.pem` for `sanjarbek17.uz` hostnames
   - Use `~/.cloudflared/cert.pem` for `bhgroup.uz` hostnames
   - Ask or verify which domain (`sanjarbek17.uz` vs `bhgroup.uz`) before routing DNS if unspecified.
3. **Copy the project scripts** (`setup_cloudflared.sh` and `setup_rustdesk_headless.sh`) to `~/cloudflare-install-script/` on the remote server and `chmod +x` them.
4. **Run `setup_cloudflared.sh`** on the server (using the tunnel name, hostname, SSH user, local SSH config nickname, and `y` for RustDesk).
5. **RustDesk permanent password**: Use the target server's user password as the permanent RustDesk password by default unless the user specifies a different one.
6. **Update `~/.ssh/config`** on the local machine with the new `Host <nickname>` entry once the tunnel is up.
7. **Write the server into the servers docs** (use the `servers-docs` skill) without being asked, once the tunnel works:
   - Probe the server live first. Check **all** disks with `lsblk` (not just `df -h /`), so a second disk isn't missed.
   - Create `<Name> Server/<Name>-Server-CONNECTION.md` in the right group folder (Madaniyat servers go in `Servers/Madaniyat Servers/`), in the format the skill describes. Include the passwords, the tunnel name and ID, and the RustDesk ID.
   - Add the server to `STATUS.md`, to both tunnel tables in `DNS-and-Cloudflare-Tunnels.md`, and to the skill's folder tree and "The servers" table.
   - If a disk is blank (no partition), tell the user and offer to format and mount it at `/mnt/hdd` (fstab by UUID with `nofail`).
