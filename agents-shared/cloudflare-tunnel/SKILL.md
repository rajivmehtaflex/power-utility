---
name: cloudflare-tunnel
description: Expose local HTTP or TCP services, dev servers, or static directories to a custom domain over Cloudflare Tunnels with DNS collision checks, isolated per-tunnel configuration, lifecycle management (start, stop, status, teardown, garbage collection), persistent user services, split-mode remote host deployment, and Cloudflare Access verification. Use when the user asks to expose a local port, app, or folder via Cloudflare Tunnel or cloudflared, manage existing skill-managed tunnels, or troubleshoot tunnel connectivity.
license: MIT
compatibility: POSIX sh, curl, cloudflared, jq; optional cf CLI or CLOUDFLARE_API_TOKEN, dig, and an interactive question tool (falls back to plain text).
metadata:
  author: rajivmehtapy
  version: "2.0"
  spec: "agentskills.io"
---

# Cloudflare Tunnel

Manage named Cloudflare Tunnels (`skill-<label>`) safely from preflight through DNS routing, connector startup, verification, persistent services, and clean teardown.

## Purpose & Non-Goals

- **Purpose**: Safely expose local or remote HTTP/TCP origins on `<label>.<zone>` using isolated per-tunnel configs under `~/.cloudflared/skill/<name>/`.
- **Non-goals**: Never use ephemeral Quick Tunnels (`trycloudflare.com`) or WARP private-network CIDR routes (`tunnel route ip`).

## 10 Safety Rules

1. **Never pass `--overwrite-dns` or `-f`** to `cloudflared`.
2. **Never bind the zone apex** (`<zone>`) or multi-level subdomains (`a.b.<zone>`); only single-level `<label>.<zone>` hostnames are allowed.
3. **Never write outside `~/.cloudflared/skill/`** (except user-level service units in `~/.config/systemd/user/` or `~/Library/LaunchAgents/` via `install-service`). Never modify `~/.cloudflared/config.yml`.
4. **Never print, log, or commit secrets** (`cert.pem`, `<id>.json`, `TUNNEL_TOKEN`, `CLOUDFLARE_API_TOKEN`, `TUNNEL_SERVICE_TOKEN_*`, or `.env` files).
5. **Never pass secrets in CLI arguments**; use environment variables or `TUNNEL_TOKEN_FILE`.
6. **Never run `pkill cloudflared`** or `killall cloudflared`; stop only the recorded PID via `scripts/tunnel.sh stop`.
7. **Delete a DNS CNAME only if its target is `<tunnel-id>.cfargotunnel.com`** (enforced by `scripts/dns.sh delete`).
8. **No public TCP exposure without explicit `yes`** from the user; prefer Cloudflare Access (see `references/access-protection.md`).
9. **Ask before installing binaries** (`cloudflared`, `jq`, etc.) and **never run `sudo cloudflared`**.
10. **Confirm the plan before creating** any tunnel, DNS record, or config.

## Harness Mapping (Interactive Questions)

- Use `AskUserQuestion` (Claude Code) or `ask_question` (Antigravity) to gather missing parameters or confirm plans.
- If no interactive question tool is available, ask in plain text and wait for the user's reply.

## Parameters & Defaults

- `label`: Single DNS label (e.g. `myapp`; lowercase alphanumeric + hyphens).
- `zone`: Cloudflare DNS zone (e.g. `example.com`).
- `fqdn`: `<label>.<zone>` (derived).
- `name`: `skill-<label>` (tunnel name & state directory under `~/.cloudflared/skill/<name>/`).
- `service`: Local origin URL on any port/protocol:
  - HTTP / WebSockets / Unix sockets: `http://127.0.0.1:<port>`, `https://127.0.0.1:<port>`, `ws://...`, `wss://...`, `unix:/path/to/app.sock`.
  - Arbitrary TCP & specialized protocols: `tcp://127.0.0.1:<port>` (Postgres, MySQL, Redis, etc.), `ssh://127.0.0.1:22`, `rdp://127.0.0.1:3389`, `smb://127.0.0.1:445`.
  - **UDP caveat**: `cloudflared tunnel ingress validate` accepts `udp://`, but public-hostname `<label>.<zone>` CNAMEs do not proxy raw UDP (raw UDP requires WARP private-network routing, which is out of scope).
- `expect`: Optional `access` when Cloudflare Access protects the hostname.
- `timeout`: `90` seconds for verification polling.

## Workflow (Steps 0–8)

Run all commands from the skill root directory (`scripts/...`, `references/...`, `assets/...`).

- **Step 0 — Preflight**: Run `sh scripts/preflight.sh` (or `sh scripts/preflight.sh --connector` on remote/ephemeral hosts; see `references/remote-hosts.md`). `cf` CLI (found on `PATH` or `./node_modules/.bin/cf`) and `CLOUDFLARE_API_TOKEN` are **optional** (only needed for Worker-route API checks and automated CNAME deletion on teardown): on remote/Colab machines without them, do **not** block or ask for `CLOUDFLARE_API_TOKEN` / `cf` install — proceed with `dig`/DoH DNS checks and `cloudflared tunnel login` (browserless URL). (If `cf` is ever installed manually, the npm package is `cf`, not `@cloudflare/cli`.)
- **Step 1 — Parameters & Origin Check**: Collect `label`, `zone`, and `service`. If serving a static directory, verify no `.env` or secret files exist in it before proceeding. Confirm explicitly if `service` is non-HTTP (`tcp://`, `ssh://`, `rdp://`, `smb://`) without Access.
- **Step 2 — DNS & Route Collision Check**: Run `sh scripts/dns.sh lookup <fqdn> <zone>` (uses `cf`, `CLOUDFLARE_API_TOKEN`, or `dig`/DoH fallback) and `sh scripts/dns.sh routes <zone> <fqdn>` (skips with `[]` if no token). If any record or Worker route exists, stop and ask the user to pick another `<label>`.
- **Step 3 — Plan & Confirm**: Run `sh scripts/tunnel.sh plan <label> <zone> [--url <target_url>] [--static-dir <dir>]`. Present the planned tunnel name, FQDN, origin URL, and state path to the user and wait for explicit confirmation.
- **Step 4 — Create Tunnel**: Run `sh scripts/tunnel.sh create <name>`.
- **Step 5 — Route DNS**: Run `sh scripts/tunnel.sh route <name> [<fqdn>]`.
- **Step 6 — Config & Validate**: Run `sh scripts/tunnel.sh config <name> [--url <target_url>] [--access-aud <aud>] [--access-team <team>]`.
- **Step 7 — Start Connector**: Run `sh scripts/tunnel.sh start <name>` (detached supervisor). For reboot persistence, run `sh scripts/tunnel.sh install-service <name>` (see `references/persistent-service.md`).
- **Step 8 — Verify**: Run `sh scripts/verify.sh http <fqdn> [--expect access] [--timeout 90]` (for `http://`, `https://`, `ws://`, `wss://`, or HTTP `unix:`) or `sh scripts/verify.sh tcp <fqdn> <local-port>` (for `tcp://`, `ssh://`, `rdp://`, `smb://`; see `references/access-protection.md` for client-side `cloudflared access tcp|ssh|rdp|smb`). If verification fails, consult `references/troubleshooting.md` and offer `teardown` to roll back cleanly.

## Lifecycle Verbs

- **Status**: `sh scripts/tunnel.sh status [<name>]` — inspect running PID, state, and `steps_done`.
- **Stop**: `sh scripts/tunnel.sh stop <name>` — write `stop` sentinel and terminate only the recorded PID.
- **Teardown**: `sh scripts/tunnel.sh teardown <name> --yes` — idempotent reverse undo of `steps_done`, ownership-checked DNS CNAME deletion, tunnel deletion, and state cleanup.
- **Garbage Collect**: `sh scripts/tunnel.sh gc [--zone <zone>] [--delete --yes]` — list or clean up orphaned `skill-`-prefixed tunnels, and (with `--zone`) sweep dangling `*.cfargotunnel.com` CNAMEs left behind by tokenless remote/Colab teardowns.

## Portability Note

All `scripts/...`, `references/...`, and `assets/...` paths are relative to this skill's root directory. Runtime state is strictly isolated to `~/.cloudflared/skill/<name>/`.
