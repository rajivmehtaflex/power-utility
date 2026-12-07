---
name: get-remote-ui
description: Provision, attach, and tear down a remote X11 GUI session (Chrome, Electron, or any Linux binary) on Modal, RunPod, GitHub Codespaces, or Google Colab, streamed to macOS over Xpra -> OpenSSH -> Cloudflare Access/Tunnel. Use when the user wants a remote browser or GUI app on a headless GPU or CPU runtime, needs to open a runtime's localhost web app in a real browser, or asks for remote UI, remote desktop, or Xpra on those providers.
license: MIT
compatibility: macOS client (OpenSSH, cloudflared, Xpra 7.x in /Applications/Xpra.app; cf CLI or CLOUDFLARE_API_TOKEN for CNAME teardown) + remote Debian/Ubuntu host (bash, curl, apt-get) reachable through an admin SSH alias
metadata:
  author: rajivmehtapy
  version: "1.0"
  spec: "agentskills.io"
---

# get-remote-ui

Provision, attach, and tear down a remote X11 GUI session streamed from a headless Linux runtime (Modal, RunPod, GitHub Codespaces, Google Colab, or custom SSH host) to macOS via **Xpra → OpenSSH → Cloudflare Access/Tunnel**.

## Architecture

1. **Split-mode Cloudflare Tunnel** via `cloudflare-tunnel`: `~/.cloudflared/cert.pem` never leaves the Mac; only the per-tunnel `credentials.json` and `config.yml` are transferred to the runtime.
2. **Isolated `sshd`** on `127.0.0.1:<sshd-port>` (default `22022`) using [assets/sshd_xpra.conf.tmpl](assets/sshd_xpra.conf.tmpl), separate from the provider's own SSH daemon.
3. **Xpra desktop session** (`xpra desktop :100`) running as user `xpra` with `dbus-run-session`, automatic client-window resizing, and optional audio (`--with-audio`) or window manager (`--with-wm`).
4. **Direct localhost access**: because the browser/app runs on the runtime, `http://localhost:<port>` works directly without SSH port forwarding.

## Intake & Parameters

Collect these parameters using `AskUserQuestion` (ZCode), `ask_question` (Antigravity), or plain text. Every parameter can also be passed as a CLI flag; `--yes` skips confirmations.

| Item / Flag | Required | Default |
|---|---|---|
| `--provider` | Yes (`modal`, `runpod`, `codespaces`, `colab`, `custom`) | None |
| `--admin-alias` | Yes (working admin SSH alias) | None |
| `--zone` | Yes (Cloudflare DNS zone) | None |
| `--label` | No | `<provider>-xpra` |
| `--app-cmd` | No | Chrome preset |
| `--with-audio` | No | Off (decided at provision time) |
| `--resolution <WxH>` | No | Follow client window |
| `--with-wm` | No | Off (`openbox` when enabled) |
| `--sshd-port <port>` | No | `22022` |
| `--identity-file <path>` | No | `~/.ssh/id_ed25519_colab_xpra` if present, else `~/.ssh/id_ed25519_<provider>_xpra` |
| `--access-team <team>` / `--access-aud <aud>` | No | Origin-side Access enforcement off |
| `--allow-no-sandbox` | No | Stop and ask if user namespaces are blocked |

## Workflow

1. **Intake & Plan**: Collect the parameters above, then present the plan: tunnel name (`skill-<label>`), FQDN (`<label>.<zone>`), service URL (`ssh://127.0.0.1:<sshd-port>`), runtime binaries to install (`xpra`, Chrome/Chromium, `cloudflared`), and the Cloudflare Access requirement. Wait for user confirmation.
2. **Mac Preflight**: Run `scripts/setup_mac.sh --preflight --provider <p> --admin-alias <alias> --zone <zone>` (read-only). Require `READY`.
3. **Mac Setup & Tunnel**: Run `scripts/setup_mac.sh --provider <p> --admin-alias <alias> --zone <zone> [...]` to configure the `~/.ssh/config` block and run `cloudflare-tunnel` `plan`, `create`, `route`, and `config` (or reuse an existing local tunnel).
4. **Provision Runtime**: Run `scripts/provision_host.sh --provider <p> [...]` to install packages, configure isolated `sshd`, start the `cloudflared` connector, start `xpra desktop :100`, emit the single-line JSON handoff, and pin the `ssh-ed25519` host key into `~/.ssh/known_hosts_<provider>_xpra`.
5. **Verify Access**: Run `verify.sh http <fqdn> --expect access` from `cloudflare-tunnel` and `ssh <provider>-xpra "xpra list"`. Refuse to attach if the hostname is not protected by Cloudflare Access.
6. **Attach**: Run `scripts/attach.sh --provider <p>` to establish the SSH ControlMaster (completing Cloudflare Access browser login if needed), start the Xpra client detached, and capture a verification screenshot to `/tmp/get-remote-ui-<provider>.png`.
7. **Report**: Output the completion report below.
8. **Teardown** (when requested): Run `scripts/teardown.sh --provider <p>`.

If any step fails after tunnel creation, stop and report what was created so far along with `tunnel.sh teardown skill-<label> --yes` — never delete tunnels or DNS records automatically on failure.

## Completion Report Format

```text
Provider:   <provider>            Admin alias: <alias>
Tunnel:     skill-<label>  ->  ssh://127.0.0.1:<sshd-port>
FQDN:       <label>.<zone>       Access: verified  Origin enforcement: <on|off>
Session:    :100 LIVE            Xpra <runtime version> (client <local version>)
Sandbox:    <ok | no-sandbox, approved by user>
Audio:      <off | on>           Display: <follows client | WxH>
Host key:   ssh-ed25519 SHA256:<fingerprint>  (pinned from the admin channel)
Attach:     ssh <provider>-xpra  |  Xpra attach ssh://<provider>-xpra/100
Teardown:   scripts/teardown.sh --provider <provider>
Reminder:   the runtime is still running and billing. Stop: <provider command>
```

## Safety Rules

1. Never copy or reference `~/.cloudflared/cert.pem` on a runtime.
2. Never set `StrictHostKeyChecking no` on the `*-xpra` SSH alias.
3. Never kill provider daemons (`pkill`/`killall` for `sshd` or `cloudflared` are forbidden). Stop only recorded PIDs after checking `/proc/<pid>/cmdline`.
4. Never edit the provider's `/etc/ssh/sshd_config` or restart its `ssh` service.
5. Never enable `set -x` or print anything while transferring `credentials.json`.
6. Never attach to an SSH origin that is not behind a verified Cloudflare Access application.
7. Never stop or delete the provider runtime unless the user explicitly asks in the current conversation. On Colab, never touch `g-check-pi-exp`, its SSH aliases, or its LaunchAgent.
8. Follow all `cloudflare-tunnel` safety rules (no `--overwrite-dns`, single-level labels only, no secrets in arguments or logs).

## References

- [references/provider-notes.md](references/provider-notes.md) — Provider-specific admin paths, persistence, sizing, and validation status.
- [references/troubleshooting.md](references/troubleshooting.md) — Common errors (1033, 502, 429, Chrome `/dev/shm`, Python ABI mismatch) and fixes.
- [scripts/common.sh](scripts/common.sh) — Shared argument parsing, state management, and binary resolution.
