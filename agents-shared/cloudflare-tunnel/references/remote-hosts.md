# Remote and Ephemeral Hosts (Split-Mode)

When exposing a service running on a remote VM, container, or ephemeral host, keep the account-wide control-plane certificate (`cert.pem`) on your trusted local machine and place only the scoped per-tunnel credential on the remote host.

## Control-Plane vs. Connector Host

| Artifact | Scope | Where It Lives |
|---|---|---|
| `cert.pem` | Account-wide (create/delete tunnels, route DNS across zones) | Trusted control-plane host only |
| `<tunnel-id>.json` | Single tunnel connector auth only | Remote/ephemeral host (`~/.cloudflared/skill/<name>/`) |
| `config.yml` | Single tunnel ingress & metrics config | Remote/ephemeral host (`~/.cloudflared/skill/<name>/`) |

**Never copy `cert.pem` to a remote, shared, or disposable host.**

## Split-Mode Workflow Over SSH

1. **Preflight on remote host (connector-only mode):**
   Run `scripts/preflight.sh --connector` over SSH. This checks OS/arch, `cloudflared` binary, and local state while skipping `cert.pem`, `cloudflared tunnel list`, and DNS API checks.
2. **Create & route on trusted control-plane host:**
   Run `scripts/tunnel.sh plan`, `create`, `route`, and `config` locally so `cert.pem` never leaves the control plane.
3. **Transfer only the per-tunnel directory:**
   Copy `~/.cloudflared/skill/<name>/` (`config.yml`, `<tunnel-id>.json`, `meta.json`) to the remote host's `~/.cloudflared/skill/<name>/` with `chmod 700` on the directory and `chmod 600` on `<tunnel-id>.json`.
   - Update `credentials-file:` in the remote `config.yml` if the remote `$HOME` differs from the local `$HOME`.
4. **Start & verify:**
   Start the connector on the remote host (`scripts/tunnel.sh start <name>` or `supervise`), then verify from the control plane (`scripts/verify.sh http <fqdn>`).

## No-Root `cloudflared` Install URLs (Linux)

Ask the user before installing binaries. Never run `sudo cloudflared`. Install to `~/.local/bin/cloudflared` (ensure `~/.local/bin` is on `PATH`):

```sh
mkdir -p ~/.local/bin
```

| Architecture (`uname -m`) | Download URL |
|---|---|
| `x86_64` (`amd64`) | `https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64` |
| `i386` / `i686` (`386`) | `https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-386` |
| `armv7l` / `armhf` (`arm`) | `https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm` |
| `aarch64` (`arm64`) | `https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64` |

Example installation:

```sh
curl -fsSL -o ~/.local/bin/cloudflared \
  "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"
chmod +x ~/.local/bin/cloudflared
```

## Cleanup of a Disposable Host

1. On the remote host (if still reachable):
   - Stop the connector (`scripts/tunnel.sh stop <name>`, or uninstall its user service if installed).
   - Remove `~/.cloudflared/skill/<name>/` so the per-tunnel credential is wiped.
2. On the trusted control-plane host:
   - Run `scripts/tunnel.sh teardown <name> --yes` to delete the DNS CNAME (only if it still points to `<tunnel-id>.cfargotunnel.com`), delete the tunnel via `cloudflared tunnel delete`, and remove local state.
