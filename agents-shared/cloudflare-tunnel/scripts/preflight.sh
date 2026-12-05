#!/bin/sh
# preflight.sh - Read-only environment and readiness check for cloudflare-tunnel.
#
# Dependencies: POSIX sh, uname, stat, ps, command
# Optional: cloudflared, cf, curl, jq, python3, dig, nc, launchctl/systemctl
#
# Usage:
#   sh preflight.sh [--connector]
#
# Exit codes:
#   0  READY
#   10 cloudflared missing
#   11 not authenticated (cert.pem missing/bad mode or cloudflared tunnel list failed)
#   12 unsupported OS

set -eu

CONNECTOR_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --connector) CONNECTOR_ONLY=1 ;;
    -h|--help)
      echo "Usage: $0 [--connector]"
      exit 0
      ;;
    *)
      echo "Error: unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

fail_not_ready() {
  code="$1"
  reason="$2"
  echo "NOT_READY: $reason"
  exit "$code"
}

# 1. OS / arch
OS_NAME=$(uname -s 2>/dev/null || echo "unknown")
ARCH_NAME=$(uname -m 2>/dev/null || echo "unknown")
echo "os: $OS_NAME"
echo "arch: $ARCH_NAME"

case "$OS_NAME" in
  Darwin|Linux) ;;
  *)
    fail_not_ready 12 "unsupported OS: $OS_NAME"
    ;;
esac

# 2. cloudflared path & version
if CLOUDFLARED_PATH=$(command -v cloudflared 2>/dev/null); then
  CLOUDFLARED_VER=$(cloudflared --version 2>/dev/null | head -n 1 || echo "unknown")
  echo "cloudflared_path: $CLOUDFLARED_PATH"
  echo "cloudflared_version: $CLOUDFLARED_VER"
else
  echo "cloudflared_path: missing"
  fail_not_ready 10 "cloudflared not found in PATH"
fi

# 3. Env overrides by name only (NEVER print values)
OVERRIDES=""
for var in TUNNEL_TOKEN TUNNEL_TOKEN_FILE TUNNEL_ORIGIN_CERT TUNNEL_CRED_FILE TUNNEL_CRED_CONTENTS TUNNEL_URL TUNNEL_METRICS TUNNEL_FORCE_PROVISIONING_DNS; do
  eval "val=\${$var:-}"
  if [ -n "$val" ]; then
    if [ -z "$OVERRIDES" ]; then
      OVERRIDES="$var"
    else
      OVERRIDES="$OVERRIDES, $var"
    fi
  fi
done
if [ -z "$OVERRIDES" ]; then
  echo "env_overrides: none"
else
  echo "env_overrides: $OVERRIDES"
fi

# 4. Tooling availability
for tool in jq curl python3 dig nc; do
  if command -v "$tool" >/dev/null 2>&1; then
    echo "tool_$tool: present"
  else
    echo "tool_$tool: missing"
  fi
done

find_cf() {
  if command -v cf >/dev/null 2>&1; then
    command -v cf
  elif [ -x "./node_modules/.bin/cf" ]; then
    printf '%s\n' "./node_modules/.bin/cf"
  else
    return 1
  fi
}

HAS_CF=0
if CF_BIN=$(find_cf 2>/dev/null); then
  HAS_CF=1
  echo "tool_cf: present ($CF_BIN)"
else
  echo "tool_cf: missing"
fi

HAS_API_TOKEN=0
if [ -n "${CLOUDFLARE_API_TOKEN:-}" ]; then
  HAS_API_TOKEN=1
  echo "cloudflare_api_token: set"
else
  echo "cloudflare_api_token: unset"
fi

# 5. cert.pem & live auth (skipped in --connector mode)
CERT_PATH="${TUNNEL_ORIGIN_CERT:-$HOME/.cloudflared/cert.pem}"
if [ "$CONNECTOR_ONLY" -eq 1 ]; then
  echo "mode: connector"
  echo "cert_pem: skipped (--connector)"
  echo "live_auth: skipped (--connector)"
else
  echo "mode: full"
  if [ ! -e "$CERT_PATH" ]; then
    echo "cert_pem: missing ($CERT_PATH)"
    fail_not_ready 11 "cert.pem not found at $CERT_PATH"
  fi

  if [ "$OS_NAME" = "Darwin" ]; then
    CERT_MODE=$(stat -f '%Lp' "$CERT_PATH" 2>/dev/null || echo "unknown")
  else
    CERT_MODE=$(stat -c '%a' "$CERT_PATH" 2>/dev/null || echo "unknown")
  fi
  echo "cert_pem: present ($CERT_PATH, mode $CERT_MODE)"
  if [ "$CERT_MODE" != "600" ]; then
    fail_not_ready 11 "cert.pem mode is $CERT_MODE, expected 600"
  fi

  # Live auth via cloudflared tunnel list -o json (treat null as 0 tunnels)
  if ! TUNNEL_JSON=$(cloudflared tunnel list -o json 2>/dev/null); then
    echo "live_auth: failed"
    fail_not_ready 11 "cloudflared tunnel list failed (not authenticated)"
  fi

  TUNNEL_COUNT=0
  if [ -n "$TUNNEL_JSON" ] && [ "$TUNNEL_JSON" != "null" ]; then
    if command -v jq >/dev/null 2>&1; then
      TUNNEL_COUNT=$(printf '%s' "$TUNNEL_JSON" | jq 'if . == null then 0 else length end' 2>/dev/null || echo "0")
    elif command -v python3 >/dev/null 2>&1; then
      TUNNEL_COUNT=$(printf '%s' "$TUNNEL_JSON" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(0 if d is None else len(d))' 2>/dev/null || echo "0")
    fi
  fi
  echo "live_auth: ok (tunnels: $TUNNEL_COUNT)"

  if [ "$HAS_CF" -eq 1 ]; then
    echo "dns_backend: cf-cli"
  elif [ "$HAS_API_TOKEN" -eq 1 ]; then
    echo "dns_backend: cloudflare-rest-api"
  else
    echo "dns_backend: dig-or-doh (note: automated CNAME deletion on teardown requires cf or CLOUDFLARE_API_TOKEN)"
  fi
fi

# 6. ~/.cloudflared/skill/ state
SKILL_DIR="$HOME/.cloudflared/skill"
if [ -d "$SKILL_DIR" ]; then
  SKILL_COUNT=$(find "$SKILL_DIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')
  echo "skill_state: $SKILL_COUNT tunnel(s) in $SKILL_DIR"
else
  echo "skill_state: none"
fi

# 7. Running connectors (PID + elapsed only, never print command args/tokens)
RUNNING_LIST=$(ps -eo pid=,etime=,comm= 2>/dev/null | awk '$3 ~ /cloudflared/ {printf "%s(%s) ", $1, $2}' || true)
if [ -z "$RUNNING_LIST" ]; then
  echo "running_connectors: none"
else
  echo "running_connectors: ${RUNNING_LIST% }"
fi

# 8. ~/.cloudflared/config.yml protection notice
USER_CONFIG="$HOME/.cloudflared/config.yml"
if [ -e "$USER_CONFIG" ]; then
  echo "user_config_yml: present (protected, will not be modified)"
else
  echo "user_config_yml: absent (protected, will not be modified)"
fi

# 9. Existing launchd / systemd service
SERVICE_FOUND="none"
if [ "$OS_NAME" = "Darwin" ]; then
  if [ -d "$HOME/Library/LaunchAgents" ]; then
    FOUND=$(find "$HOME/Library/LaunchAgents" -maxdepth 1 -name 'com.cloudflare.cloudflared*.plist' 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ',' | sed 's/,$//' || true)
    if [ -n "$FOUND" ]; then
      SERVICE_FOUND="$FOUND"
    fi
  fi
elif [ "$OS_NAME" = "Linux" ]; then
  if [ -d "$HOME/.config/systemd/user" ]; then
    FOUND=$(find "$HOME/.config/systemd/user" -maxdepth 1 -name 'cloudflare-tunnel*.service' 2>/dev/null | xargs -n1 basename 2>/dev/null | tr '\n' ',' | sed 's/,$//' || true)
    if [ -n "$FOUND" ]; then
      SERVICE_FOUND="$FOUND"
    fi
  fi
fi
echo "existing_services: $SERVICE_FOUND"

echo "READY"
exit 0
