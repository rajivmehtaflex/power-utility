#!/bin/sh
# tunnel.sh - Manage skill-scoped Cloudflare Tunnels under ~/.cloudflared/skill/<name>/.
#
# Dependencies: POSIX sh, cloudflared, jq (or python3)
# Optional: dns.sh (sibling script), launchctl (macOS), systemctl (Linux)
#
# Usage:
#   sh tunnel.sh plan <label> <zone> [--url <target_url>] [--static-dir <dir>]
#   sh tunnel.sh create <tunnel-name>
#   sh tunnel.sh route <tunnel-name> [<fqdn>]
#   sh tunnel.sh config <tunnel-name> [--url <target_url>] [--no-tls-verify] [--access-aud <aud>] [--access-team <team>]
#   sh tunnel.sh start <tunnel-name>
#   sh tunnel.sh supervise <tunnel-name>
#   sh tunnel.sh status [<tunnel-name>]
#   sh tunnel.sh stop <tunnel-name>
#   sh tunnel.sh install-service <tunnel-name>
#   sh tunnel.sh uninstall-service <tunnel-name>
#   sh tunnel.sh teardown <tunnel-name> --yes
#   sh tunnel.sh gc [--zone <zone>] [--delete --yes]

set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
SKILL_ROOT=$(CDPATH='' cd -- "$SCRIPT_DIR/.." && pwd)
SKILL_STATE_DIR="${HOME}/.cloudflared/skill"

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
}

die() {
  echo "Error: $*" >&2
  exit 1
}

find_cf() {
  if command -v cf >/dev/null 2>&1; then
    command -v cf
  elif [ -x "./node_modules/.bin/cf" ]; then
    printf '%s\n' "./node_modules/.bin/cf"
  else
    return 1
  fi
}

tunnel_dir() {
  printf '%s/%s\n' "$SKILL_STATE_DIR" "$1"
}

meta_path() {
  printf '%s/%s/meta.json\n' "$SKILL_STATE_DIR" "$1"
}

require_meta() {
  m=$(meta_path "$1")
  [ -f "$m" ] || die "tunnel '$1' not found (missing $m)"
  printf '%s\n' "$m"
}

json_get() {
  file="$1"
  key="$2"
  if command -v jq >/dev/null 2>&1; then
    jq -r --arg k "$key" '.[$k] // empty' "$file"
  else
    python3 -c 'import sys,json; d=json.load(open(sys.argv[1])); v=d.get(sys.argv[2],""); print("" if v is None else v)' "$file" "$key"
  fi
}

json_has_step() {
  file="$1"
  step="$2"
  if command -v jq >/dev/null 2>&1; then
    jq -e --arg s "$step" '(.steps_done // []) | index($s) != null' "$file" >/dev/null 2>&1
  else
    python3 -c 'import sys,json; d=json.load(open(sys.argv[1])); sys.exit(0 if sys.argv[2] in (d.get("steps_done") or []) else 1)' "$file" "$step"
  fi
}

atomic_write() {
  target="$1"
  tmp="${target}.tmp.$$"
  cat >"$tmp"
  mv -f "$tmp" "$target"
}

meta_set_field() {
  file="$1"
  key="$2"
  val="$3"
  is_num="${4:-0}"
  if command -v jq >/dev/null 2>&1; then
    if [ "$is_num" -eq 1 ]; then
      jq --arg k "$key" --argjson v "$val" '.[$k] = $v' "$file" | atomic_write "$file"
    else
      jq --arg k "$key" --arg v "$val" '.[$k] = $v' "$file" | atomic_write "$file"
    fi
  else
    python3 -c '
import sys, json
f, k, v, is_num = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
with open(f) as fh: d = json.load(fh)
d[k] = int(v) if is_num else v
print(json.dumps(d, indent=2))
' "$file" "$key" "$val" "$is_num" | atomic_write "$file"
  fi
}

meta_add_step() {
  file="$1"
  step="$2"
  if command -v jq >/dev/null 2>&1; then
    jq --arg s "$step" '.steps_done = ((.steps_done // []) + [$s] | unique)' "$file" | atomic_write "$file"
  else
    python3 -c '
import sys, json
f, s = sys.argv[1], sys.argv[2]
with open(f) as fh: d = json.load(fh)
steps = d.get("steps_done") or []
if s not in steps: steps.append(s)
d["steps_done"] = steps
print(json.dumps(d, indent=2))
' "$file" "$step" | atomic_write "$file"
  fi
}

meta_remove_step() {
  file="$1"
  step="$2"
  if command -v jq >/dev/null 2>&1; then
    jq --arg s "$step" '.steps_done = ((.steps_done // []) | map(select(. != $s)))' "$file" | atomic_write "$file"
  else
    python3 -c '
import sys, json
f, s = sys.argv[1], sys.argv[2]
with open(f) as fh: d = json.load(fh)
d["steps_done"] = [x for x in (d.get("steps_done") or []) if x != s]
print(json.dumps(d, indent=2))
' "$file" "$step" | atomic_write "$file"
  fi
}

pick_free_port() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()'
  else
    echo "20241"
  fi
}

check_static_dir_safe() {
  dir="$1"
  [ -d "$dir" ] || {
    echo "Error: static dir does not exist: $dir" >&2
    exit 2
  }
  bad=$(find "$dir" -maxdepth 4 \( \
    -name '.env' -o -name '.env.*' -o -name '*.pem' -o -name '*.key' -o \
    -name 'id_rsa' -o -name 'id_ed25519' -o -name 'credentials.json' -o \
    -name '*.p12' -o -name '*.pfx' -o -name '.git' \
  \) 2>/dev/null | head -n 5 || true)
  if [ -n "$bad" ]; then
    echo "Error: refusing to expose static dir '$dir' containing sensitive file(s):" >&2
    printf '%s\n' "$bad" >&2
    exit 2
  fi
}

cmd_plan() {
  [ $# -ge 2 ] || usage
  label="$1"
  zone="$2"
  shift 2

  target_url="http://127.0.0.1:8080"
  static_dir=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --url) [ $# -ge 2 ] || usage; target_url="$2"; shift 2 ;;
      --static-dir) [ $# -ge 2 ] || usage; static_dir="$2"; shift 2 ;;
      *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
  done

  # Validate label: single-level DNS label only (no dots, no apex, no leading/trailing hyphen)
  case "$label" in
    ""|*.*|-*|*-)
      echo "Error: invalid label '$label' (must be a single DNS label with no dots; apex and multi-level hostnames are blocked)" >&2
      exit 2
      ;;
  esac
  if printf '%s' "$label" | grep -qE '[^a-zA-Z0-9-]'; then
    echo "Error: invalid label '$label' (allowed: alphanumeric and hyphens)" >&2
    exit 2
  fi
  if [ -z "$zone" ] || [ "$label" = "$zone" ]; then
    echo "Error: invalid zone '$zone'" >&2
    exit 2
  fi

  if [ -n "$static_dir" ]; then
    check_static_dir_safe "$static_dir"
  fi

  fqdn="${label}.${zone}"

  # Check existing DNS records before writing anything (uses cf, REST, or dig/DoH)
  if [ -x "$SCRIPT_DIR/dns.sh" ]; then
    existing=$("$SCRIPT_DIR/dns.sh" lookup "$fqdn" "$zone" 2>/dev/null || echo "[]")
    rec_count=0
    if command -v jq >/dev/null 2>&1; then
      rec_count=$(printf '%s' "$existing" | jq 'length' 2>/dev/null || echo "0")
    else
      rec_count=$(printf '%s' "$existing" | python3 -c 'import sys,json; print(len(json.load(sys.stdin)))' 2>/dev/null || echo "0")
    fi
    if [ "$rec_count" -gt 0 ]; then
      echo "Error: DNS record(s) already exist for $fqdn in zone $zone; refusing to overwrite" >&2
      exit 3
    fi
  fi

  case "$label" in
    skill-*) tunnel_name="$label" ;;
    *) tunnel_name="skill-${label}" ;;
  esac

  dir=$(tunnel_dir "$tunnel_name")
  if [ -e "$dir" ]; then
    die "tunnel directory already exists: $dir"
  fi

  mkdir -p "$dir"
  chmod 700 "$dir"

  now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
  m=$(meta_path "$tunnel_name")
  cat <<EOF | atomic_write "$m"
{
  "schema": 2,
  "name": "$tunnel_name",
  "label": "$label",
  "zone": "$zone",
  "fqdn": "$fqdn",
  "tunnel_id": "",
  "record_id": "",
  "target_url": "$target_url",
  "metrics_port": 0,
  "pid": 0,
  "steps_done": [],
  "created_at": "$now"
}
EOF

  echo "tunnel_name: $tunnel_name"
  echo "fqdn: $fqdn"
  echo "zone: $zone"
  echo "target_url: $target_url"
  echo "dir: $dir"
}

cmd_create() {
  [ $# -eq 1 ] || usage
  name="$1"
  m=$(require_meta "$name")
  dir=$(tunnel_dir "$name")
  cred_file="$dir/credentials.json"

  cloudflared tunnel create --credentials-file "$cred_file" "$name" >&2
  [ -f "$cred_file" ] || die "credentials.json was not created at $cred_file"
  chmod 600 "$cred_file"

  if command -v jq >/dev/null 2>&1; then
    tid=$(jq -r '.TunnelID // empty' "$cred_file")
  else
    tid=$(python3 -c 'import sys,json; print(json.load(open(sys.argv[1])).get("TunnelID",""))' "$cred_file")
  fi

  if [ -z "$tid" ]; then
    tlist=$(cloudflared tunnel list -n "$name" -o json 2>/dev/null || echo "null")
    if [ "$tlist" != "null" ] && [ -n "$tlist" ]; then
      if command -v jq >/dev/null 2>&1; then
        tid=$(printf '%s' "$tlist" | jq -r '.[0].id // empty')
      else
        tid=$(printf '%s' "$tlist" | python3 -c 'import sys,json; d=json.load(sys.stdin) or []; print(d[0]["id"] if d else "")')
      fi
    fi
  fi

  [ -n "$tid" ] || die "could not determine tunnel ID for $name"
  meta_set_field "$m" "tunnel_id" "$tid"
  meta_add_step "$m" "created"
  echo "tunnel_id: $tid"
}

cmd_route() {
  [ $# -ge 1 ] && [ $# -le 2 ] || usage
  name="$1"
  m=$(require_meta "$name")
  fqdn="${2:-$(json_get "$m" fqdn)}"
  zone=$(json_get "$m" zone)
  [ -n "$fqdn" ] || die "fqdn is empty"

  # NEVER pass --overwrite-dns or -f
  cloudflared tunnel route dns "$name" "$fqdn" >&2
  meta_add_step "$m" "routed"

  if [ -x "$SCRIPT_DIR/dns.sh" ] && { find_cf >/dev/null 2>&1 || [ -n "${CLOUDFLARE_API_TOKEN:-}" ]; }; then
    recs=$("$SCRIPT_DIR/dns.sh" lookup "$fqdn" "$zone" 2>/dev/null || echo "[]")
    if command -v jq >/dev/null 2>&1; then
      rid=$(printf '%s' "$recs" | jq -r '.[0].id // empty' 2>/dev/null || true)
    else
      rid=$(printf '%s' "$recs" | python3 -c 'import sys,json; d=json.load(sys.stdin) or []; print(d[0].get("id","") if d else "")' 2>/dev/null || true)
    fi
    if [ -n "$rid" ]; then
      meta_set_field "$m" "record_id" "$rid"
    fi
  fi
  echo "routed: $fqdn -> $name"
}

cmd_config() {
  [ $# -ge 1 ] || usage
  name="$1"
  shift
  m=$(require_meta "$name")
  dir=$(tunnel_dir "$name")

  target_url=$(json_get "$m" target_url)
  access_aud=""
  access_team=""
  no_tls_verify=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --url) [ $# -ge 2 ] || usage; target_url="$2"; shift 2 ;;
      --no-tls-verify) no_tls_verify=1; shift ;;
      --access-aud) [ $# -ge 2 ] || usage; access_aud="$2"; shift 2 ;;
      --access-team) [ $# -ge 2 ] || usage; access_team="$2"; shift 2 ;;
      *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
  done

  tid=$(json_get "$m" tunnel_id)
  fqdn=$(json_get "$m" fqdn)
  [ -n "$tid" ] || die "tunnel_id not set; run create first"
  [ -n "$target_url" ] || target_url="http://127.0.0.1:8080"

  mport=$(pick_free_port)
  cfg="$dir/config.yml"

  {
    printf 'tunnel: %s\n' "$tid"
    printf 'credentials-file: %s/credentials.json\n' "$dir"
    printf 'metrics: 127.0.0.1:%s\n' "$mport"
    printf 'ingress:\n'
    printf '  - hostname: %s\n' "$fqdn"
    printf '    service: %s\n' "$target_url"
    if [ "$no_tls_verify" -eq 1 ] || { [ -n "$access_aud" ] && [ -n "$access_team" ]; }; then
      printf '    originRequest:\n'
      if [ "$no_tls_verify" -eq 1 ]; then
        printf '      noTLSVerify: true\n'
      fi
      if [ -n "$access_aud" ] && [ -n "$access_team" ]; then
        printf '      access:\n'
        printf '        required: true\n'
        printf '        teamName: %s\n' "$access_team"
        printf '        audTag:\n'
        printf '          - %s\n' "$access_aud"
      fi
    fi
    printf '  - service: http_status:404\n'
  } | atomic_write "$cfg"

  cloudflared tunnel --config "$cfg" ingress validate >&2
  meta_set_field "$m" "target_url" "$target_url"
  meta_set_field "$m" "metrics_port" "$mport" 1
  meta_add_step "$m" "configured"
  echo "config: $cfg (metrics 127.0.0.1:$mport)"
}

cmd_supervise() {
  [ $# -eq 1 ] || usage
  name="$1"
  dir=$(tunnel_dir "$name")
  cfg="$dir/config.yml"
  pidfile="$dir/cloudflared.pid"
  logfile="$dir/cloudflared.log"
  stopfile="$dir/stop"

  [ -f "$cfg" ] || die "missing config.yml at $cfg"

  proto_flag=""
  while [ ! -e "$stopfile" ]; do
    set +e
    if [ -n "$proto_flag" ]; then
      cloudflared tunnel --config "$cfg" --pidfile "$pidfile" --logfile "$logfile" --protocol "$proto_flag" run
    else
      cloudflared tunnel --config "$cfg" --pidfile "$pidfile" --logfile "$logfile" run
    fi
    rc=$?
    set -e

    [ -e "$stopfile" ] && break
    if [ "$rc" -ne 0 ]; then
      proto_flag="http2"
    fi
    sleep 2
  done
}

cmd_start() {
  [ $# -eq 1 ] || usage
  name="$1"
  m=$(require_meta "$name")
  dir=$(tunnel_dir "$name")
  mport=$(json_get "$m" metrics_port)
  [ -n "$mport" ] && [ "$mport" != "0" ] || die "metrics_port not configured; run config first"

  rm -f "$dir/stop"
  nohup "$0" supervise "$name" >/dev/null 2>&1 &
  sup_pid=$!
  printf '%s\n' "$sup_pid" | atomic_write "$dir/supervisor.pid"
  meta_set_field "$m" "pid" "$sup_pid" 1

  wait_max="${START_TIMEOUT:-60}"
  elapsed=0
  while [ "$elapsed" -lt "$wait_max" ]; do
    if cloudflared tunnel --metrics "127.0.0.1:${mport}" ready >/dev/null 2>&1; then
      meta_add_step "$m" "started"
      echo "started: $name (supervisor pid $sup_pid, metrics 127.0.0.1:$mport)"
      return 0
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done

  echo "Error: tunnel $name did not become ready within ${wait_max}s" >&2
  return 1
}

cmd_stop() {
  [ $# -eq 1 ] || usage
  name="$1"
  dir=$(tunnel_dir "$name")
  [ -d "$dir" ] || die "tunnel dir not found: $dir"

  : >"$dir/stop"
  for pfile in "$dir/supervisor.pid" "$dir/cloudflared.pid"; do
    if [ -f "$pfile" ]; then
      pid=$(tr -d ' \n\r' <"$pfile" || true)
      if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
        kill "$pid" 2>/dev/null || true
        i=0
        while [ "$i" -lt 10 ] && kill -0 "$pid" 2>/dev/null; do
          sleep 1
          i=$((i + 1))
        done
      fi
      rm -f "$pfile"
    fi
  done
  if [ -f "$dir/meta.json" ]; then
    meta_set_field "$dir/meta.json" "pid" "0" 1
    meta_remove_step "$dir/meta.json" "started"
  fi
  echo "stopped: $name"
}

cmd_status() {
  if [ $# -eq 1 ]; then
    name="$1"
    m=$(require_meta "$name")
    dir=$(tunnel_dir "$name")
    fqdn=$(json_get "$m" fqdn)
    tid=$(json_get "$m" tunnel_id)
    mport=$(json_get "$m" metrics_port)
    running="no"
    if [ -f "$dir/cloudflared.pid" ]; then
      cpid=$(tr -d ' \n\r' <"$dir/cloudflared.pid" || true)
      if [ -n "$cpid" ] && kill -0 "$cpid" 2>/dev/null; then
        running="yes (pid $cpid)"
      fi
    elif [ -f "$dir/supervisor.pid" ]; then
      spid=$(tr -d ' \n\r' <"$dir/supervisor.pid" || true)
      if [ -n "$spid" ] && kill -0 "$spid" 2>/dev/null; then
        running="yes (supervisor pid $spid)"
      fi
    fi
    echo "name: $name"
    echo "fqdn: $fqdn"
    echo "tunnel_id: $tid"
    echo "metrics_port: $mport"
    echo "running: $running"
    return 0
  fi

  if [ ! -d "$SKILL_STATE_DIR" ]; then
    echo "No skill tunnels found."
    return 0
  fi
  for d in "$SKILL_STATE_DIR"/*; do
    [ -d "$d" ] || continue
    b=$(basename "$d")
    cmd_status "$b"
    echo "---"
  done
}

cmd_install_service() {
  [ $# -eq 1 ] || usage
  name="$1"
  m=$(require_meta "$name")
  dir=$(tunnel_dir "$name")
  os=$(uname -s)

  if [ "$os" = "Darwin" ]; then
    plist_dir="$HOME/Library/LaunchAgents"
    mkdir -p "$plist_dir"
    plist="$plist_dir/com.cloudflare.cloudflared.skill.${name}.plist"
    tmpl="$SKILL_ROOT/assets/com.cloudflare.cloudflared.skill.plist"
    cf_bin=$(command -v cloudflared)
    if [ -f "$tmpl" ]; then
      sed -e "s|__NAME__|${name}|g" -e "s|__CLOUDFLARED__|${cf_bin}|g" -e "s|__HOME__|${HOME}|g" "$tmpl" | atomic_write "$plist"
    else
      cat <<EOF | atomic_write "$plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.cloudflare.cloudflared.skill.${name}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${cf_bin}</string>
    <string>tunnel</string>
    <string>--config</string>
    <string>${dir}/config.yml</string>
    <string>run</string>
  </array>
  <key>KeepAlive</key>
  <true/>
  <key>RunAtLoad</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${dir}/launchd.stdout.log</string>
  <key>StandardErrorPath</key>
  <string>${dir}/launchd.stderr.log</string>
</dict>
</plist>
EOF
    fi
    launchctl load -w "$plist" 2>/dev/null || true
    echo "installed launchd service: $plist"
  elif [ "$os" = "Linux" ]; then
    unit_dir="$HOME/.config/systemd/user"
    mkdir -p "$unit_dir"
    unit="$unit_dir/cloudflare-tunnel@.service"
    tmpl="$SKILL_ROOT/assets/cloudflare-tunnel@.service"
    if [ -f "$tmpl" ]; then
      cp "$tmpl" "$unit"
    else
      cf_bin=$(command -v cloudflared)
      cat <<EOF | atomic_write "$unit"
[Unit]
Description=Cloudflare Tunnel (%i)
After=network-online.target

[Service]
ExecStart=${cf_bin} --config %h/.cloudflared/skill/%i/config.yml run
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
EOF
    fi
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user enable --now "cloudflare-tunnel@${name}" 2>/dev/null || true
    echo "installed systemd user service: cloudflare-tunnel@${name}"
  else
    die "unsupported OS for service installation: $os"
  fi

  meta_add_step "$m" "service_installed"
}

cmd_uninstall_service() {
  [ $# -eq 1 ] || usage
  name="$1"
  m=$(meta_path "$name")
  os=$(uname -s)

  if [ "$os" = "Darwin" ]; then
    plist="$HOME/Library/LaunchAgents/com.cloudflare.cloudflared.skill.${name}.plist"
    if [ -f "$plist" ]; then
      launchctl unload -w "$plist" 2>/dev/null || true
      rm -f "$plist"
      echo "uninstalled launchd service: $plist"
    fi
  elif [ "$os" = "Linux" ]; then
    systemctl --user disable --now "cloudflare-tunnel@${name}" 2>/dev/null || true
    echo "uninstalled systemd user service: cloudflare-tunnel@${name}"
  fi

  if [ -f "$m" ]; then
    meta_remove_step "$m" "service_installed"
  fi
}

cmd_teardown() {
  [ $# -ge 1 ] || usage
  name="$1"
  shift
  confirmed=0
  for arg in "$@"; do
    case "$arg" in
      --yes) confirmed=1 ;;
      *) echo "Error: unknown option: $arg" >&2; exit 1 ;;
    esac
  done
  [ "$confirmed" -eq 1 ] || die "teardown requires --yes"

  dir=$(tunnel_dir "$name")
  m=$(meta_path "$name")
  if [ ! -f "$m" ]; then
    if [ -d "$dir" ]; then
      rm -rf "$dir"
    fi
    echo "teardown: $name (nothing to undo)"
    return 0
  fi

  tid=$(json_get "$m" tunnel_id)
  fqdn=$(json_get "$m" fqdn)
  zone=$(json_get "$m" zone)
  rid=$(json_get "$m" record_id)

  # Reverse undo of steps_done
  if json_has_step "$m" "service_installed"; then
    cmd_uninstall_service "$name"
  fi

  if json_has_step "$m" "started" || [ -f "$dir/supervisor.pid" ] || [ -f "$dir/cloudflared.pid" ]; then
    cmd_stop "$name"
  fi

  if json_has_step "$m" "routed"; then
    if [ -z "$rid" ] && [ -x "$SCRIPT_DIR/dns.sh" ] && [ -n "$fqdn" ] && [ -n "$zone" ]; then
      recs=$("$SCRIPT_DIR/dns.sh" lookup "$fqdn" "$zone" 2>/dev/null || echo "[]")
      if command -v jq >/dev/null 2>&1; then
        rid=$(printf '%s' "$recs" | jq -r '.[0].id // empty' 2>/dev/null || true)
      else
        rid=$(printf '%s' "$recs" | python3 -c 'import sys,json; d=json.load(sys.stdin) or []; print(d[0].get("id","") if d else "")' 2>/dev/null || true)
      fi
    fi
    if [ -n "$rid" ] && [ -n "$tid" ] && [ -n "$zone" ] && [ -x "$SCRIPT_DIR/dns.sh" ]; then
      set +e
      "$SCRIPT_DIR/dns.sh" delete "$rid" "$tid" "$zone"
      del_rc=$?
      set -e
      if [ "$del_rc" -eq 4 ]; then
        echo "Note: cloudflared has no DNS-delete command (cert.pem cannot delete DNS records), and neither cf nor CLOUDFLARE_API_TOKEN is set." >&2
        echo "Leftover CNAME: ${fqdn} -> ${tid}.cfargotunnel.com" >&2
        echo "To clean it up: (a) run 'sh scripts/tunnel.sh gc --zone ${zone} --delete --yes' from a trusted host with cf/token, or (b) install cf ('npm install -g cf && cf auth login') or set CLOUDFLARE_API_TOKEN and re-run gc." >&2
      elif [ "$del_rc" -ne 0 ]; then
        echo "Warning: ownership-checked DNS delete did not remove $rid (exit $del_rc)" >&2
      fi
    elif ! find_cf >/dev/null 2>&1 && [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
      echo "Note: cloudflared has no DNS-delete command (cert.pem cannot delete DNS records), and neither cf nor CLOUDFLARE_API_TOKEN is set." >&2
      echo "Leftover CNAME: ${fqdn} -> ${tid}.cfargotunnel.com" >&2
      echo "To clean it up: (a) run 'sh scripts/tunnel.sh gc --zone ${zone} --delete --yes' from a trusted host with cf/token, or (b) install cf ('npm install -g cf && cf auth login') or set CLOUDFLARE_API_TOKEN and re-run gc." >&2
    fi
  fi

  if json_has_step "$m" "created"; then
    cloudflared tunnel cleanup "$name" >/dev/null 2>&1 || true
    cloudflared tunnel delete -f "$name" >/dev/null 2>&1 || true
  fi

  rm -rf "$dir"
  echo "teardown complete: $name"
}

cmd_gc() {
  do_delete=0
  confirmed=0
  gc_zone=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --delete) do_delete=1; shift ;;
      --yes) confirmed=1; shift ;;
      --zone) [ $# -ge 2 ] || usage; gc_zone="$2"; shift 2 ;;
      *) echo "Error: unknown option: $1" >&2; exit 1 ;;
    esac
  done

  if [ "$do_delete" -eq 1 ] && [ "$confirmed" -ne 1 ]; then
    die "gc --delete requires --yes"
  fi

  tjson=$(cloudflared tunnel list -o json 2>/dev/null || echo "null")
  if [ "$tjson" = "null" ] || [ -z "$tjson" ]; then
    names=""
  elif command -v jq >/dev/null 2>&1; then
    names=$(printf '%s' "$tjson" | jq -r '.[] | select(.name | startswith("skill-")) | .name' 2>/dev/null || true)
  else
    names=$(printf '%s' "$tjson" | python3 -c 'import sys,json; d=json.load(sys.stdin) or []; print("\n".join(x["name"] for x in d if (x.get("name") or "").startswith("skill-")))' 2>/dev/null || true)
  fi

  if [ -z "$names" ]; then
    echo "gc: no skill-prefixed tunnels found"
  else
    for tname in $names; do
      if [ "$do_delete" -eq 1 ]; then
        if [ -d "$(tunnel_dir "$tname")" ]; then
          cmd_teardown "$tname" --yes
        else
          cloudflared tunnel cleanup "$tname" >/dev/null 2>&1 || true
          cloudflared tunnel delete -f "$tname" >/dev/null 2>&1 || true
          echo "gc deleted remote tunnel: $tname"
        fi
      else
        echo "gc candidate: $tname"
      fi
    done
  fi

  if [ -n "$gc_zone" ] && [ -x "$SCRIPT_DIR/dns.sh" ]; then
    set +e
    orphans=$("$SCRIPT_DIR/dns.sh" orphans "$gc_zone")
    orc=$?
    set -e
    if [ "$orc" -eq 4 ]; then
      echo "gc: skipping dangling CNAME check for $gc_zone (cf/CLOUDFLARE_API_TOKEN unavailable)" >&2
      return 0
    elif [ "$orc" -ne 0 ]; then
      echo "Warning: dns.sh orphans failed for $gc_zone (exit $orc)" >&2
      return 0
    fi

    if command -v jq >/dev/null 2>&1; then
      rows=$(printf '%s' "$orphans" | jq -r '.[] | [.id, .tunnel_id, .name, .content] | @tsv' 2>/dev/null || true)
    else
      rows=$(printf '%s' "$orphans" | python3 -c 'import sys,json; print("\n".join("%s\t%s\t%s\t%s" % (r["id"],r["tunnel_id"],r["name"],r["content"]) for r in json.load(sys.stdin)))' 2>/dev/null || true)
    fi

    if [ -z "$rows" ]; then
      echo "gc: no dangling cfargotunnel.com CNAMEs in $gc_zone"
    else
      printf '%s\n' "$rows" | while IFS='	' read -r rid rtid rname rcontent; do
        [ -n "$rid" ] || continue
        if [ "$do_delete" -eq 1 ]; then
          "$SCRIPT_DIR/dns.sh" delete "$rid" "$rtid" "$gc_zone"
        else
          echo "gc orphan_cname: $rname -> $rcontent (id: $rid)"
        fi
      done
    fi
  fi
}

[ $# -ge 1 ] || usage
sub="$1"
shift

case "$sub" in
  plan) cmd_plan "$@" ;;
  create) cmd_create "$@" ;;
  route) cmd_route "$@" ;;
  config) cmd_config "$@" ;;
  start) cmd_start "$@" ;;
  supervise) cmd_supervise "$@" ;;
  status) cmd_status "$@" ;;
  stop) cmd_stop "$@" ;;
  install-service) cmd_install_service "$@" ;;
  uninstall-service) cmd_uninstall_service "$@" ;;
  teardown) cmd_teardown "$@" ;;
  gc) cmd_gc "$@" ;;
  -h|--help) usage ;;
  *) usage ;;
esac
