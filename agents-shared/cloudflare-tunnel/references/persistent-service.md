# Persistent Service Management

By default, `scripts/tunnel.sh start` runs a detached user-space supervisor loop (`supervise`) under `~/.cloudflared/skill/<name>/`. For tunnels that must survive reboots or logouts, install a per-tunnel user service.

## Why Not `cloudflared service install`?

Cloudflare's built-in `cloudflared service install` has a **one-service limit** per host and installs a global system unit (requiring `sudo` and writing outside `~/.cloudflared/skill/`). If you try to install a second tunnel with it, it fails with a `service already installed` error.

Instead, this skill uses per-tunnel user-level units from `assets/`:

- **Linux (systemd user unit)**: `assets/cloudflare-tunnel@.service`
- **macOS (launchd user agent)**: `assets/com.cloudflare.cloudflared.skill.plist`

## Installing a Persistent Service

```sh
sh scripts/tunnel.sh install-service <name>
```

### Linux (`systemd --user`)

- Copies `assets/cloudflare-tunnel@.service` to `~/.config/systemd/user/cloudflare-tunnel@.service`.
- Enables and starts `cloudflare-tunnel@<name>.service` via `systemctl --user enable --now`.
- **Important (`loginctl enable-linger`)**: By default, systemd user services stop when the user logs out. To keep the tunnel running after logout/reboot without an active login session, enable linger:
  ```sh
  loginctl enable-linger "$USER"
  ```
- Inspect logs with: `journalctl --user -u cloudflare-tunnel@<name>.service -f`.

### macOS (`launchd`)

- Renders `assets/com.cloudflare.cloudflared.skill.plist` with `<name>` and the user's `$HOME` into `~/Library/LaunchAgents/com.cloudflare.cloudflared.skill.<name>.plist`.
- Loads the agent with `launchctl bootstrap gui/$(id -u) <plist>` (or `launchctl load -w`).
- Logs are written to `~/.cloudflared/skill/<name>/cloudflared.out.log` and `cloudflared.err.log`.

## Uninstalling a Persistent Service

```sh
sh scripts/tunnel.sh uninstall-service <name>
```

This stops and disables the user service/agent and removes the per-tunnel unit/plist file without touching any other tunnels or `~/.cloudflared/config.yml`.
