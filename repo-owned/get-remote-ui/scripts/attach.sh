#!/usr/bin/env bash
# attach.sh - Verify Cloudflare Access, ensure ControlMaster and remote session, and attach Xpra client.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/common.sh"

usage() {
  cat <<'EOF'
Usage:
  attach.sh --provider <name> [options]

EOF
  gru_print_common_flags
}

_pre_provider=""
_prev=""
for _arg in "$@"; do
  if [[ "$_prev" == "--provider" ]]; then
    _pre_provider="$_arg"
    break
  fi
  _prev="$_arg"
done
if [[ -n "$_pre_provider" ]]; then
  GRU_PROVIDER="$_pre_provider"
  gru_load_state "$_pre_provider" || true
fi

gru_parse_args "$@"
gru_resolve_defaults
gru_check_cf_tunnel_skill
gru_resolve_xpra_bin

[[ -n "${GRU_FQDN}" ]] || gru_die "FQDN is unknown. Run setup_mac.sh first or pass --zone."

# 1. Access gate: refuse to open SSH to an unprotected hostname
verify_sh="${CF_TUNNEL_SKILL_DIR}/scripts/verify.sh"
if ! sh "${verify_sh}" http "${GRU_FQDN}" --expect access; then
  gru_die "Cloudflare Access verification failed for ${GRU_FQDN}. Refusing to attach."
fi

# 2. Ensure SSH ControlMaster is live (triggers Cloudflare Access login if needed)
if ! ssh -O check "${GRU_SSH_ALIAS}" >/dev/null 2>&1; then
  ssh -O exit "${GRU_SSH_ALIAS}" >/dev/null 2>&1 || true
  gru_log "Opening SSH ControlMaster for ${GRU_SSH_ALIAS}..."
  ssh -fN "${GRU_SSH_ALIAS}"
fi

# 3. Check remote Xpra session :100 and restart from /etc/get-remote-ui/session.env if not live
xpra_list_out="$(ssh "${GRU_SSH_ALIAS}" "xpra list" 2>&1 || true)"
if ! grep -qE 'LIVE.*:100|:100.*LIVE' <<< "${xpra_list_out}"; then
  gru_log "Remote session :100 is not live; starting from /etc/get-remote-ui/session.env..."
  ssh "${GRU_SSH_ALIAS}" 'sh -s' <<'REMOTE_EOF'
set -eu
if [ ! -f /etc/get-remote-ui/session.env ]; then
  echo "Missing /etc/get-remote-ui/session.env on runtime" >&2
  exit 1
fi
# shellcheck disable=SC1091
. /etc/get-remote-ui/session.env

xpra_ver="$(xpra --version 2>/dev/null | head -n1 | sed -n 's/[^0-9]*\([0-9][0-9]*\).*/\1/p')"
subcmd="desktop"
if [ -n "${xpra_ver}" ] && [ "${xpra_ver}" -lt 7 ] 2>/dev/null; then
  subcmd="start-desktop"
fi

set -- "$subcmd" :100 \
  --daemon=yes \
  --systemd-run=no \
  --socket-dirs=~/.xpra \
  --exit-with-children=yes \
  --mdns=no \
  --html=no

if [ "${AUDIO:-0}" = "1" ]; then
  set -- "$@" --pulseaudio=yes --speaker=on --microphone=on
else
  set -- "$@" --audio=no
fi

if [ -n "${RESOLUTION:-}" ]; then
  set -- "$@" "--resize-display=${RESOLUTION}"
fi

if [ "${WITH_WM:-0}" = "1" ]; then
  set -- "$@" --start=openbox
fi

if [ -n "${APP_CMD:-}" ]; then
  set -- "$@" "--start-child=dbus-run-session -- ${APP_CMD}"
fi

exec xpra "$@"
REMOTE_EOF
fi

# 4. Compare remote and local Xpra major versions
remote_ver="$(ssh "${GRU_SSH_ALIAS}" "xpra version" 2>/dev/null | head -n1 | grep -Eo '[0-9]+(\.[0-9]+)*' | head -n1 || true)"
local_ver="$("${XPRA_BIN}" --version 2>/dev/null | head -n1 | grep -Eo '[0-9]+(\.[0-9]+)*' | head -n1 || true)"

if [[ -n "${remote_ver}" && -n "${local_ver}" ]]; then
  remote_major="${remote_ver%%.*}"
  local_major="${local_ver%%.*}"
  if [[ "${remote_major}" != "${local_major}" ]]; then
    gru_warn "Xpra major version mismatch: remote=${remote_ver}, local=${local_ver}"
    if [[ "${GRU_YES}" != "1" ]]; then
      printf 'Continue attaching despite major version mismatch? [y/N] ' >&2
      read -r reply
      case "${reply}" in
        y|Y|yes|YES) ;;
        *) gru_die "Aborted due to Xpra major version mismatch." ;;
      esac
    fi
  fi
fi

# 5. Start Xpra client detached
log_dir="${HOME}/Library/Logs"
mkdir -p "${log_dir}"
log_file="${log_dir}/get-remote-ui-${GRU_PROVIDER}.log"

xpra_args=(
  attach "ssh://${GRU_SSH_ALIAS}/100"
  --ssh=ssh
  --clipboard=yes
  --desktop-scaling=auto
  --encoding=auto
)
if [[ "${GRU_WITH_AUDIO}" == "1" ]]; then
  xpra_args+=(--speaker=on --microphone=on)
fi

gru_log "Starting Xpra client detached (log: ${log_file})..."
nohup "${XPRA_BIN}" "${xpra_args[@]}" >"${log_file}" 2>&1 </dev/null &
client_pid=$!
sleep 2
if ! kill -0 "${client_pid}" 2>/dev/null; then
  gru_warn "Xpra client exited shortly after launch; check ${log_file}"
fi

# 6. Capture screenshot as evidence that the app rendered
screenshot_path="/tmp/get-remote-ui-${GRU_PROVIDER}.png"
if "${XPRA_BIN}" screenshot "${screenshot_path}" "ssh://${GRU_SSH_ALIAS}/100" >/dev/null 2>&1; then
  gru_log "Screenshot captured: ${screenshot_path}"
else
  gru_warn "Could not capture Xpra screenshot at ${screenshot_path}"
fi
