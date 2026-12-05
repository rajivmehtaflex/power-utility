# Cloudflare Access Protection

When exposing private dashboards, admin panels, internal APIs, or TCP services (SSH, databases), place Cloudflare Access in front of the hostname instead of leaving it public.

## Zero Trust Onboarding Caveat

Cloudflare Zero Trust **requires a payment method on file even for the Free tier** (up to 50 users). If the account has never completed Zero Trust onboarding in the Cloudflare dashboard, creating an Access application will fail or prompt for billing setup first. Inform the user of this requirement before assuming Access is ready.

## Self-Hosted App Setup (HTTP/HTTPS)

1. Open the **Cloudflare Zero Trust** dashboard -> **Access** -> **Applications** -> **Add an application**.
2. Choose **Self-hosted**.
3. Set:
   - **Application name**: descriptive label (e.g. `skill-myapp`).
   - **Session Duration**: e.g. `24 hours`.
   - **Application domain**: the exact `<label>.<zone>` FQDN routed to the tunnel.
4. Add an **Allow** policy:
   - **Include** rule: e.g. `Emails` matching the user's email address, or an authorized group/domain.
5. Save the application.

## Verifying Access Protection

Run `verify.sh` with `--expect access`:

```sh
sh scripts/verify.sh http <fqdn> --expect access --timeout 90
```

- **Expected result**: HTTP `302` redirect whose `Location` header points to `*.cloudflareaccess.com`.
- Without `--expect access`, `verify.sh` treats a `302` to `*.cloudflareaccess.com` as a failure (exit `1`) so unauthenticated public checks do not silently pass an Access wall.

## Client Auth for TCP, SSH, RDP, and SMB (`cloudflared access`)

For non-HTTP origins (`tcp://`, `ssh://`, `rdp://`, `smb://` — e.g. Postgres, MySQL, Redis, SSH, Remote Desktop, SMB), clients connect through a local `cloudflared access` listener (or SSH `ProxyCommand`):

### Interactive User Login

```sh
cloudflared access login https://<fqdn>

# Arbitrary TCP (e.g. Postgres 5432, MySQL 3306, Redis 6379)
cloudflared access tcp --hostname <fqdn> --url tcp://127.0.0.1:<local-port>

# SSH (or add to ~/.ssh/config via `cloudflared access ssh-config --hostname <fqdn>`)
ssh -o ProxyCommand="cloudflared access ssh --hostname %h" <user>@<fqdn>

# RDP / SMB
cloudflared access rdp --hostname <fqdn> --url rdp://127.0.0.1:3389
cloudflared access smb --hostname <fqdn> --url smb://127.0.0.1:445
```

### Non-Interactive Service Token Auth

Create a **Service Token** in Zero Trust -> **Access** -> **Service Auth** -> **Service Tokens** and add a **Service Auth** policy to the application. Pass the credentials via environment variables — **never** as CLI flags:

```sh
export TUNNEL_SERVICE_TOKEN_ID="<client-id>"
export TUNNEL_SERVICE_TOKEN_SECRET="<client-secret>"
cloudflared access tcp --hostname <fqdn> --url tcp://127.0.0.1:<local-port>
```

Never print, log, or commit `TUNNEL_SERVICE_TOKEN_ID` or `TUNNEL_SERVICE_TOKEN_SECRET`.
