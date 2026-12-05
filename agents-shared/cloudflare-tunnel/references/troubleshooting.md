# Troubleshooting

## Error 1033 (Argo Tunnel Error)
- **Cause**: Cloudflare's edge cannot reach any active `cloudflared` connector for the tunnel.
- **Fix**: Check `scripts/tunnel.sh status <name>` and `~/.cloudflared/skill/<name>/cloudflared.log`. Start or restart the connector (`scripts/tunnel.sh start <name>`).

## 502 Bad Gateway
- **Cause**: `cloudflared` is connected to the edge, but the local origin service is down, listening on the wrong port/interface, or rejecting the connection.
- **Fix**: Verify the local origin is listening on the exact host/port configured in `~/.cloudflared/skill/<name>/config.yml` (e.g., `curl -I http://127.0.0.1:<port>`). If the origin binds only to `localhost` vs `127.0.0.1` (IPv6 `::1` vs IPv4), match the address in `service:`.

## `ERR_TOO_MANY_REDIRECTS`
- **Cause**: Cloudflare SSL/TLS encryption mode is set to **Flexible** while the origin redirects HTTP to HTTPS, causing an infinite redirect loop.
- **Fix**: In Cloudflare Dashboard -> **SSL/TLS** -> **Overview**, set encryption mode to **Full** or **Full (strict)**.

## `websocket: bad handshake`
- **Cause**: Origin rejected the WebSocket upgrade request (e.g., mismatched `Host` header, CORS/Origin check, or TLS verification failure on local HTTPS).
- **Fix**: Ensure the origin accepts WebSocket upgrades on that path. If the origin expects a specific `Host` header or uses a self-signed TLS cert, add `httpHostHeader` or `noTLSVerify: true` under `originRequest:` in `config.yml`.

## TLS Handshake Failure on Multi-Level Hostnames (`a.b.example.com`)
- **Cause**: Cloudflare Universal SSL only covers the apex (`example.com`) and first-level wildcard (`*.example.com`). A multi-level subdomain like `a.b.example.com` has no edge certificate unless you purchase **Advanced Certificate Manager**.
- **Fix**: Always use a single-level hostname (`<label>.<zone>`, e.g., `myapp.example.com`).

## `x509: certificate signed by unknown authority` (Proxy Cert)
- **Cause**: Either a corporate/MITM HTTPS proxy is intercepting outbound traffic from `cloudflared` to Cloudflare's edge, or the local origin presents a self-signed certificate.
- **Fix**: For a local HTTPS origin with a self-signed cert, set `noTLSVerify: true` (or `caPool`) in `originRequest:`. For an outbound corporate proxy, trust the proxy CA in the OS certificate store or run `cloudflared` with `--protocol http2` if QUIC/HTTP3 is blocked.

## `service already installed`
- **Cause**: Running `cloudflared service install` when a global system service already exists (it supports only one service per machine).
- **Fix**: Do not use `cloudflared service install`. Use `scripts/tunnel.sh install-service <name>` instead, which installs per-tunnel user units (`systemd --user` or `launchd`).

## Existing `A` / `AAAA` / `CNAME` Record
- **Cause**: `cloudflared tunnel route dns` refuses to overwrite an existing DNS record (and this skill forbids `--overwrite-dns` / `-f`).
- **Fix**: Run `scripts/dns.sh lookup <fqdn> <zone>` to inspect the existing record. Choose a different `<label>`, or if it is an orphaned CNAME pointing to a dead `<id>.cfargotunnel.com` owned by you, delete it explicitly after confirming with the user.

## Auth Failure / Expired `cert.pem`
- **Cause**: `~/.cloudflared/cert.pem` is missing, has wrong permissions (must be `600`), or its API token was revoked.
- **Fix**: On your trusted control-plane host, re-authenticate with `cloudflared tunnel login` and verify `chmod 600 ~/.cloudflared/cert.pem`, then re-run `scripts/preflight.sh`.
