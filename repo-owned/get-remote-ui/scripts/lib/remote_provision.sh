#!/usr/bin/env bash
# remote_provision.sh - Idempotent remote runtime provisioner for get-remote-ui.
# Streamed over the admin SSH alias; all logs go to stderr and only the
# single-line JSON handoff object is written to stdout.

set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

log() {
  printf '[remote-provision] %s\n' "$*" >&2
}

warn() {
  printf '[remote-provision] WARNING: %s\n' "$*" >&2
}

die() {
  printf '[remote-provision] ERROR: %s\n' "$*" >&2
  exit 1
}

b64_decode() {
  local val="${1:-}"
  [[ -n "${val}" ]] || return 0
  if printf '%s' "${val}" | base64 --decode >/dev/null 2>&1; then
    printf '%s' "${val}" | base64 --decode
  else
    printf '%s' "${val}" | base64 -d
  fi
}

SUDO=""
init_privilege_context() {
  if [[ "$(id -u)" -eq 0 ]]; then
    SUDO=""
  elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    SUDO="sudo -n"
  else
    die "Must run as root or with passwordless sudo (sudo -n)."
  fi
}

run_root() {
  if [[ -n "${SUDO}" ]]; then
    ${SUDO} "$@"
  else
    "$@"
  fi
}

write_root_file() {
  local dest="$1"
  local mode="$2"
  if [[ -n "${SUDO}" ]]; then
    ${SUDO} tee "${dest}" >/dev/null
    ${SUDO} chmod "${mode}" "${dest}"
  else
    cat > "${dest}"
    chmod "${mode}" "${dest}"
  fi
}

derive_xpra_python_from_so() {
  local so_path="$1"
  local tag=""
  if [[ -n "${so_path}" ]]; then
    tag="${so_path##*cpython-}"
    tag="${tag%%-*}"
    if [[ "${#tag}" -ge 2 ]]; then
      printf '/usr/bin/python%s.%s\n' "${tag:0:1}" "${tag:1}"
    fi
  fi
}

json_escape() {
  local s="${1:-}"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "${s}"
}

emit_handoff_json() {
  local audio_json="false"
  if [[ "${WITH_AUDIO}" == "1" ]]; then
    audio_json="true"
  fi
  printf '{"provider":"%s","fqdn":"%s","tunnel":"%s","sshd_port":%s,"metrics_port":%s,"display":":100","xpra_version":"%s","xpra_major_version":"%s","ssh_host_ed25519_sha256":"%s","ssh_host_ed25519_pub":"%s","sandbox_status":"%s","audio":%s,"session_live":%s,"tunnel_ready":%s}\n' \
    "$(json_escape "${PROVIDER}")" \
    "$(json_escape "${FQDN}")" \
    "$(json_escape "${TUNNEL_NAME}")" \
    "${SSHD_PORT}" \
    "${METRICS_PORT}" \
    "$(json_escape "${XPRA_VERSION}")" \
    "$(json_escape "${XPRA_MAJOR_VERSION}")" \
    "$(json_escape "${HOST_KEY_SHA256}")" \
    "$(json_escape "${HOST_KEY_PUB}")" \
    "$(json_escape "${SANDBOX_STATUS}")" \
    "${audio_json}" \
    "${SESSION_LIVE}" \
    "${TUNNEL_READY}"
}

pid_matches_cmdline() {
  local pidfile="$1"
  local pattern="$2"
  [[ -f "${pidfile}" ]] || return 1
  local pid
  pid="$(tr -d ' \n\r' < "${pidfile}" 2>/dev/null || true)"
  [[ -n "${pid}" ]] || return 1
  kill -0 "${pid}" 2>/dev/null || return 1
  if [[ -r "/proc/${pid}/cmdline" ]]; then
    local cmdline
    cmdline="$(tr '\0' ' ' < "/proc/${pid}/cmdline" 2>/dev/null || true)"
    grep -Fq -- "${pattern}" <<< "${cmdline}"
    return $?
  fi
  return 1
}

stop_recorded_pid() {
  local pidfile="$1"
  local pattern="$2"
  if pid_matches_cmdline "${pidfile}" "${pattern}"; then
    local pid
    pid="$(tr -d ' \n\r' < "${pidfile}")"
    run_root kill "${pid}" 2>/dev/null || true
    local i=0
    while [[ "${i}" -lt 10 ]] && kill -0 "${pid}" 2>/dev/null; do
      sleep 0.5
      i=$((i + 1))
    done
  fi
}

port_in_use_by_other() {
  local port="$1"
  local our_pid=""
  if [[ -f /run/sshd_xpra.pid ]]; then
    our_pid="$(tr -d ' \n\r' < /run/sshd_xpra.pid 2>/dev/null || true)"
  fi
  if command -v ss >/dev/null 2>&1; then
    local line
    line="$(ss -ltnp "sport = :${port}" 2>/dev/null | grep -E "127\.0\.0\.1:${port}|0\.0\.0\.0:${port}|\*:${port}|\[::\]:${port}" || true)"
    if [[ -n "${line}" ]]; then
      if [[ -n "${our_pid}" ]] && grep -q "pid=${our_pid}," <<< "${line}"; then
        return 1
      fi
      return 0
    fi
  fi
  return 1
}

# Decode inputs from base64 environment variables
PROVIDER="$(b64_decode "${GRU_PROVIDER_B64:-}")"
FQDN="$(b64_decode "${GRU_FQDN_B64:-}")"
TUNNEL_NAME="$(b64_decode "${GRU_TUNNEL_NAME_B64:-}")"
SSHD_PORT="$(b64_decode "${GRU_SSHD_PORT_B64:-}")"
METRICS_PORT="$(b64_decode "${GRU_METRICS_PORT_B64:-}")"
APP_CMD="$(b64_decode "${GRU_APP_CMD_B64:-}")"
WITH_AUDIO="$(b64_decode "${GRU_WITH_AUDIO_B64:-}")"
WITH_WM="$(b64_decode "${GRU_WITH_WM_B64:-}")"
RESOLUTION="$(b64_decode "${GRU_RESOLUTION_B64:-}")"
ALLOW_NO_SANDBOX="$(b64_decode "${GRU_ALLOW_NO_SANDBOX_B64:-}")"
PUBKEY="$(b64_decode "${GRU_PUBKEY_B64:-}")"
SSHD_TMPL="$(b64_decode "${GRU_SSHD_TMPL_B64:-}")"
RUN_TUNNEL_SCRIPT="$(b64_decode "${GRU_RUN_TUNNEL_B64:-}")"

PROVIDER="${PROVIDER:-custom}"
SSHD_PORT="${SSHD_PORT:-22022}"
METRICS_PORT="${METRICS_PORT:-20241}"
WITH_AUDIO="${WITH_AUDIO:-0}"
WITH_WM="${WITH_WM:-0}"
ALLOW_NO_SANDBOX="${ALLOW_NO_SANDBOX:-0}"

XPRA_VERSION=""
XPRA_MAJOR_VERSION=""
HOST_KEY_SHA256=""
HOST_KEY_PUB=""
SANDBOX_STATUS="ok"
SESSION_LIVE="false"
TUNNEL_READY="false"

# Step 1: Context
init_privilege_context

# Step 2: OS and architecture
[[ -r /etc/os-release ]] || die "/etc/os-release not found; unsupported OS."
# shellcheck disable=SC1091
VERSION_CODENAME="$(. /etc/os-release && printf '%s' "${VERSION_CODENAME:-}")"
case "${VERSION_CODENAME}" in
  bullseye|bookworm|trixie|forky|sid|xenial|jammy|noble) ;;
  *)
    die "Unsupported Debian/Ubuntu codename '${VERSION_CODENAME}'. Supported: bullseye, bookworm, trixie, forky, sid, xenial, jammy, noble."
    ;;
esac

ARCH="$(uname -m)"
case "${ARCH}" in
  x86_64)
    CF_ARCH="amd64"
    CHROME_BIN="google-chrome-stable"
    ;;
  aarch64|arm64)
    CF_ARCH="arm64"
    CHROME_BIN="chromium"
    ;;
  *)
    die "Unsupported architecture '${ARCH}'. Expected x86_64 or aarch64."
    ;;
esac

# Step 3: xpra user and quick sandbox probe
if ! id xpra >/dev/null 2>&1; then
  log "Creating xpra user..."
  run_root useradd -m -s /bin/bash xpra
fi
run_root usermod -p '*' xpra

if ! run_root runuser -u xpra -- unshare --user --pid --fork true >/dev/null 2>&1; then
  if [[ -z "${APP_CMD}" && "${ALLOW_NO_SANDBOX}" != "1" ]]; then
    SANDBOX_STATUS="blocked"
    warn "Unprivileged user namespaces (unshare --user) are blocked on this runtime."
    emit_handoff_json
    die "Chromium sandbox is blocked. Re-run with --allow-no-sandbox only if this is a disposable runtime."
  fi
  warn "unshare --user failed; continuing because --allow-no-sandbox is enabled or custom --app-cmd is used."
fi

# Step 4: Packages
if [[ ! -x /usr/local/bin/cloudflared ]] && ! command -v cloudflared >/dev/null 2>&1; then
  log "Installing cloudflared (${CF_ARCH}) to /usr/local/bin/cloudflared..."
  cf_url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-${CF_ARCH}"
  run_root curl -fsSL -o /usr/local/bin/cloudflared "${cf_url}"
  run_root chmod 0755 /usr/local/bin/cloudflared
fi

log "Updating apt metadata and installing base prerequisites..."
run_root apt-get update -qq >&2
run_root apt-get install -y -qq ca-certificates curl gnupg >&2

if [[ ! -f /usr/share/keyrings/xpra.asc ]] || [[ ! -f /etc/apt/sources.list.d/xpra.sources ]]; then
  log "Configuring Xpra apt repository for ${VERSION_CODENAME}..."
  run_root mkdir -p /usr/share/keyrings /etc/apt/sources.list.d
  run_root curl -fsSL -o /usr/share/keyrings/xpra.asc https://xpra.org/xpra.asc
  run_root curl -fsSL -o /etc/apt/sources.list.d/xpra.sources "https://xpra.org/repos/${VERSION_CODENAME}/xpra.sources"
  run_root apt-get update -qq >&2
fi

xpra_pkgs=(xpra xpra-x11 xvfb dbus-x11 fonts-liberation fonts-noto-color-emoji)
if [[ "${WITH_AUDIO}" == "1" ]]; then
  xpra_pkgs+=(xpra-audio-server)
fi
if [[ "${WITH_WM}" == "1" ]]; then
  xpra_pkgs+=(openbox)
fi
if [[ ! -x /usr/sbin/sshd ]]; then
  xpra_pkgs+=(openssh-server)
fi

log "Installing Xpra and desktop packages: ${xpra_pkgs[*]}..."
run_root apt-get install -y -qq "${xpra_pkgs[@]}" >&2

if [[ -z "${APP_CMD}" ]]; then
  if [[ "${ARCH}" == "x86_64" ]]; then
    if ! command -v google-chrome-stable >/dev/null 2>&1; then
      log "Installing Google Chrome (amd64)..."
      run_root mkdir -p /usr/share/keyrings /etc/apt/sources.list.d
      curl -fsSL https://dl.google.com/linux/linux_signing_key.pub | run_root gpg --dearmor --yes -o /usr/share/keyrings/google-chrome.gpg
      printf 'deb [arch=amd64 signed-by=/usr/share/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main\n' | write_root_file /etc/apt/sources.list.d/google-chrome.list 0644
      run_root apt-get update -qq >&2
      run_root apt-get install -y -qq google-chrome-stable >&2
    fi
  else
    if ! command -v chromium >/dev/null 2>&1; then
      log "Installing Chromium (arm64)..."
      run_root apt-get install -y -qq chromium >&2
    fi
  fi
fi

# Step 5: Python guard
so_file="$(find /usr/lib/python3/dist-packages/xpra -name '*.cpython-*.so' 2>/dev/null | head -n1 || true)"
want_py="$(derive_xpra_python_from_so "${so_file}")"
if ! run_root runuser -u xpra -- xpra version >/dev/null 2>&1; then
  log "Default xpra failed; probing Python interpreter (${want_py:-auto})..."
  for py in "${want_py}" /usr/bin/python3 "$(command -v python3 2>/dev/null || true)"; do
    [[ -n "${py}" && -x "${py}" ]] || continue
    "${py}" -c 'import xpra.util.rectangle' 2>/dev/null || continue
    printf '#!/bin/sh\nexec %s /usr/bin/xpra "$@"\n' "${py}" | write_root_file /usr/local/bin/xpra 0755
    break
  done
fi

XPRA_VERSION="$(run_root runuser -u xpra -- xpra version | awk 'NR==1 {print $NF}')" || die "xpra version failed even after Python guard."
[[ -n "${XPRA_VERSION}" ]] || die "Unable to determine Xpra version."
XPRA_MAJOR_VERSION="${XPRA_VERSION%%.*}"
log "Xpra version: ${XPRA_VERSION} (major: ${XPRA_MAJOR_VERSION})"

# Step 6: Isolated sshd
[[ -n "${PUBKEY}" ]] || die "GRU_PUBKEY_B64 is empty; cannot configure authorized_keys."
[[ -n "${SSHD_TMPL}" ]] || die "GRU_SSHD_TMPL_B64 is empty; cannot configure sshd_xpra.conf."

if port_in_use_by_other "${SSHD_PORT}"; then
  die "Port 127.0.0.1:${SSHD_PORT} is already in use by another process. Choose a different --sshd-port."
fi

run_root ssh-keygen -A >&2
run_root mkdir -p /run/sshd
run_root mkdir -p /home/xpra/.ssh
run_root chmod 0700 /home/xpra/.ssh
printf 'restrict %s\n' "${PUBKEY}" | write_root_file /home/xpra/.ssh/authorized_keys 0600
run_root chown -R xpra:xpra /home/xpra/.ssh

rendered_sshd_conf="${SSHD_TMPL//__SSHD_PORT__/${SSHD_PORT}}"
rendered_sshd_conf="${rendered_sshd_conf//__HOST_KEY__/\/etc\/ssh\/ssh_host_ed25519_key}"

sshd_conf_changed=1
if [[ -f /etc/ssh/sshd_xpra.conf ]]; then
  existing_conf="$(run_root cat /etc/ssh/sshd_xpra.conf 2>/dev/null || true)"
  if [[ "${existing_conf}" == "${rendered_sshd_conf}" ]]; then
    sshd_conf_changed=0
  fi
fi

if [[ "${sshd_conf_changed}" -eq 1 ]]; then
  printf '%s\n' "${rendered_sshd_conf}" | write_root_file /etc/ssh/sshd_xpra.conf 0644
fi

run_root sshd -t -f /etc/ssh/sshd_xpra.conf >&2

if pid_matches_cmdline /run/sshd_xpra.pid "sshd_xpra.conf"; then
  if [[ "${sshd_conf_changed}" -eq 1 ]]; then
    log "Reloading isolated sshd due to config change..."
    stop_recorded_pid /run/sshd_xpra.pid "sshd_xpra.conf"
    run_root /usr/sbin/sshd -f /etc/ssh/sshd_xpra.conf -E /var/log/sshd_xpra.log
  else
    log "Isolated sshd already running with current config."
  fi
else
  log "Starting isolated sshd on 127.0.0.1:${SSHD_PORT}..."
  run_root /usr/sbin/sshd -f /etc/ssh/sshd_xpra.conf -E /var/log/sshd_xpra.log
fi

HOST_KEY_PUB="$(awk '{print $2}' /etc/ssh/ssh_host_ed25519_key.pub)"
HOST_KEY_SHA256="$(ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub | awk '{print $2}')"

# Step 7: Connector
TUNNEL_DIR="/var/lib/get-remote-ui/tunnel"
TUNNEL_CFG="${TUNNEL_DIR}/config.yml"
TUNNEL_CRED="${TUNNEL_DIR}/credentials.json"
RUN_TUNNEL_BIN="/var/lib/get-remote-ui/run_tunnel.sh"

[[ -f "${TUNNEL_CFG}" ]] || die "Missing ${TUNNEL_CFG}; transfer tunnel files first."
[[ -f "${TUNNEL_CRED}" ]] || die "Missing ${TUNNEL_CRED}; transfer tunnel files first."
[[ -n "${RUN_TUNNEL_SCRIPT}" ]] || die "GRU_RUN_TUNNEL_B64 is empty."

printf '%s\n' "${RUN_TUNNEL_SCRIPT}" | write_root_file "${RUN_TUNNEL_BIN}" 0755

CF_BIN="$(command -v cloudflared || printf '/usr/local/bin/cloudflared')"
run_root "${CF_BIN}" tunnel --config "${TUNNEL_CFG}" ingress validate >&2

if ! pid_matches_cmdline "${TUNNEL_DIR}/supervisor.pid" "${TUNNEL_CFG}"; then
  log "Starting cloudflared connector supervisor..."
  run_root rm -f "${TUNNEL_DIR}/stop"
  if [[ -n "${SUDO}" ]]; then
    ${SUDO} bash -c "nohup setsid '${RUN_TUNNEL_BIN}' --config '${TUNNEL_CFG}' --pidfile '${TUNNEL_DIR}/cloudflared.pid' --logfile '${TUNNEL_DIR}/cloudflared.log' --stopfile '${TUNNEL_DIR}/stop' --metrics '127.0.0.1:${METRICS_PORT}' </dev/null >'${TUNNEL_DIR}/supervisor.log' 2>&1 & echo \$! > '${TUNNEL_DIR}/supervisor.pid'"
  else
    nohup setsid "${RUN_TUNNEL_BIN}" \
      --config "${TUNNEL_CFG}" \
      --pidfile "${TUNNEL_DIR}/cloudflared.pid" \
      --logfile "${TUNNEL_DIR}/cloudflared.log" \
      --stopfile "${TUNNEL_DIR}/stop" \
      --metrics "127.0.0.1:${METRICS_PORT}" \
      </dev/null >"${TUNNEL_DIR}/supervisor.log" 2>&1 &
    printf '%s\n' "$!" > "${TUNNEL_DIR}/supervisor.pid"
  fi
else
  log "Connector supervisor already running."
fi

ready_wait=0
while [[ "${ready_wait}" -lt 60 ]]; do
  if curl -fsS "http://127.0.0.1:${METRICS_PORT}/ready" >/dev/null 2>&1; then
    TUNNEL_READY="true"
    break
  fi
  sleep 2
  ready_wait=$((ready_wait + 2))
done
[[ "${TUNNEL_READY}" == "true" ]] || die "cloudflared connector did not become ready on 127.0.0.1:${METRICS_PORT}/ready within 60s."

# Step 8: Real sandbox check (Chrome preset only)
if [[ -z "${APP_CMD}" ]]; then
  if run_root runuser -u xpra -- "${CHROME_BIN}" --headless=new --disable-gpu --no-first-run --dump-dom about:blank >/dev/null 2>&1; then
    SANDBOX_STATUS="ok"
  else
    if [[ "${ALLOW_NO_SANDBOX}" == "1" ]]; then
      SANDBOX_STATUS="no-sandbox"
      warn "Headless Chrome sandbox probe failed; applying --no-sandbox as approved."
    else
      SANDBOX_STATUS="blocked"
      emit_handoff_json
      die "Headless Chrome sandbox probe failed. Re-run with --allow-no-sandbox only for disposable runtimes."
    fi
  fi
fi

# Step 9: Session
if [[ -n "${APP_CMD}" ]]; then
  FINAL_APP_CMD="${APP_CMD}"
else
  FINAL_APP_CMD="${CHROME_BIN} --ozone-platform=x11 --disable-dev-shm-usage --no-first-run --no-default-browser-check --password-store=basic"
  if [[ "${SANDBOX_STATUS}" == "no-sandbox" ]]; then
    FINAL_APP_CMD="${FINAL_APP_CMD} --no-sandbox"
  fi
fi

run_root mkdir -p /etc/get-remote-ui
{
  printf 'APP_CMD=%q\n' "${FINAL_APP_CMD}"
  printf 'AUDIO=%q\n' "${WITH_AUDIO}"
  printf 'RESOLUTION=%q\n' "${RESOLUTION}"
  printf 'WITH_WM=%q\n' "${WITH_WM}"
} | write_root_file /etc/get-remote-ui/session.env 0644

if grep -q ':100' < <(run_root runuser -u xpra -- xpra list 2>/dev/null || true); then
  log "Stopping existing Xpra :100 session..."
  run_root runuser -u xpra -- xpra stop :100 >&2 || true
  sleep 1
fi

xpra_subcmd="desktop"
if [[ "${XPRA_MAJOR_VERSION}" -lt 7 ]] 2>/dev/null; then
  xpra_subcmd="start-desktop"
fi

xpra_args=(
  "${xpra_subcmd}" ":100"
  "--daemon=yes"
  "--systemd-run=no"
  "--socket-dirs=~/.xpra"
  "--exit-with-children=yes"
  "--mdns=no"
  "--html=no"
)

if [[ "${WITH_AUDIO}" == "1" ]]; then
  xpra_args+=("--pulseaudio=yes" "--speaker=on" "--microphone=on")
else
  xpra_args+=("--audio=no")
fi

if [[ -n "${RESOLUTION}" ]]; then
  xpra_args+=("--resize-display=${RESOLUTION}")
fi

if [[ "${WITH_WM}" == "1" ]]; then
  xpra_args+=("--start=openbox")
fi

xpra_args+=("--start-child=dbus-run-session -- ${FINAL_APP_CMD}")

log "Starting Xpra ${xpra_subcmd} :100..."
run_root runuser -u xpra -- xpra "${xpra_args[@]}" >&2

if grep -q ':100' < <(run_root runuser -u xpra -- xpra list 2>/dev/null || true); then
  SESSION_LIVE="true"
else
  die "Xpra session :100 did not come up."
fi

# Step 10: Handoff JSON (single line on stdout)
emit_handoff_json
