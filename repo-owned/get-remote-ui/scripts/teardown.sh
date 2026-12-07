#!/usr/bin/env bash
# teardown.sh - Cleanly tear down remote session/tunnel/sshd and local Mac SSH/tunnel state.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/common.sh"

usage() {
  cat <<'EOF'
Usage:
  teardown.sh --provider <name> [--admin-alias <alias>] [--zone <zone>] [--label <label>]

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

stop_local_xpra_client() {
  local target="ssh://${GRU_SSH_ALIAS}/100"
  local pids
  pids="$(ps -eo pid=,args= 2>/dev/null | awk -v t="${target}" 'index($0, t) > 0 && $0 ~ /[Xx]pra/ {print $1}' || true)"
  if [[ -n "${pids}" ]]; then
    local pid
    for pid in ${pids}; do
      if kill -0 "${pid}" 2>/dev/null; then
        kill "${pid}" 2>/dev/null || true
        gru_log "Stopped local Xpra client (PID ${pid})"
      fi
    done
  fi
}

remove_ssh_block() {
  local ssh_config="${HOME}/.ssh/config"
  [[ -f "${ssh_config}" ]] || return 0

  local begin_marker="# BEGIN get-remote-ui: ${GRU_SSH_ALIAS}"
  local end_marker="# END get-remote-ui: ${GRU_SSH_ALIAS}"

  if ! grep -Fq "${begin_marker}" "${ssh_config}" 2>/dev/null; then
    return 0
  fi

  local orig_mode="600"
  if stat -f '%Lp' "${ssh_config}" >/dev/null 2>&1; then
    orig_mode="$(stat -f '%Lp' "${ssh_config}")"
  elif stat -c '%a' "${ssh_config}" >/dev/null 2>&1; then
    orig_mode="$(stat -c '%a' "${ssh_config}")"
  fi
  local ts
  ts="$(date +%Y%m%d%H%M%S)"
  cp -p "${ssh_config}" "${ssh_config}.bak.${ts}"

  local tmp_file
  tmp_file="$(mktemp "${ssh_config}.tmp.XXXXXX")"
  awk -v b="${begin_marker}" -v e="${end_marker}" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    !skip { print }
  ' "${ssh_config}" > "${tmp_file}"

  chmod "${orig_mode}" "${tmp_file}"
  mv -f "${tmp_file}" "${ssh_config}"
  gru_log "Removed managed SSH block '${GRU_SSH_ALIAS}' from ${ssh_config}"
}

print_manual_remote_cleanup() {
  cat >&2 <<'EOF'
Manual remote cleanup commands (run as root or with sudo on the runtime):
  runuser -u xpra -- xpra stop :100 || true
  if [ -f /var/lib/get-remote-ui/tunnel/cloudflared.pid ]; then
    pid=$(cat /var/lib/get-remote-ui/tunnel/cloudflared.pid 2>/dev/null || true)
    if [ -n "$pid" ] && grep -q "cloudflared" "/proc/$pid/cmdline" 2>/dev/null; then
      kill "$pid" || true
    fi
  fi
  if [ -f /var/lib/get-remote-ui/tunnel/supervisor.pid ]; then
    pid=$(cat /var/lib/get-remote-ui/tunnel/supervisor.pid 2>/dev/null || true)
    if [ -n "$pid" ] && grep -q "run_tunnel.sh" "/proc/$pid/cmdline" 2>/dev/null; then
      kill "$pid" || true
    fi
  fi
  if [ -f /run/sshd_xpra.pid ]; then
    pid=$(cat /run/sshd_xpra.pid 2>/dev/null || true)
    if [ -n "$pid" ] && grep -q "sshd_xpra.conf" "/proc/$pid/cmdline" 2>/dev/null; then
      kill "$pid" || true
    fi
  fi
  rm -rf /var/lib/get-remote-ui/
EOF
}

# 1. Close local Xpra client and SSH ControlMaster
stop_local_xpra_client
ssh -O exit "${GRU_SSH_ALIAS}" >/dev/null 2>&1 || true

# 2. Remote cleanup over admin alias
remote_failed=0
if [[ -n "${GRU_ADMIN_ALIAS}" ]]; then
  if ! ssh "${GRU_ADMIN_ALIAS}" 'sh -s' <<'REMOTE_EOF'
set -eu
SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  if sudo -n true 2>/dev/null; then
    SUDO="sudo -n"
  else
    echo "Neither root nor passwordless sudo available" >&2
    exit 1
  fi
fi

$SUDO runuser -u xpra -- xpra stop :100 >/dev/null 2>&1 || true

# Stop connector supervisor and cloudflared by recorded PIDs after checking cmdline
touch_stop="/var/lib/get-remote-ui/tunnel/stop"
if [ -d /var/lib/get-remote-ui/tunnel ]; then
  $SUDO touch "$touch_stop" 2>/dev/null || true
fi

stop_by_pidfile() {
  pidfile="$1"
  expected="$2"
  [ -f "$pidfile" ] || return 0
  pid=$(cat "$pidfile" 2>/dev/null || true)
  case "$pid" in
    ''|*[!0-9]*) return 0 ;;
  esac
  if [ -r "/proc/$pid/cmdline" ] && tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -Fq "$expected"; then
    $SUDO kill "$pid" 2>/dev/null || true
    i=0
    while [ "$i" -lt 10 ] && kill -0 "$pid" 2>/dev/null; do
      sleep 1
      i=$((i + 1))
    done
    if kill -0 "$pid" 2>/dev/null; then
      $SUDO kill -9 "$pid" 2>/dev/null || true
    fi
  fi
}

stop_by_pidfile "/var/lib/get-remote-ui/tunnel/supervisor.pid" "run_tunnel.sh"
stop_by_pidfile "/var/lib/get-remote-ui/tunnel/cloudflared.pid" "cloudflared"
stop_by_pidfile "/run/sshd_xpra.pid" "sshd_xpra.conf"

$SUDO rm -rf /var/lib/get-remote-ui/
REMOTE_EOF
  then
    gru_warn "Admin SSH alias '${GRU_ADMIN_ALIAS}' is unreachable or remote cleanup failed."
    print_manual_remote_cleanup
    remote_failed=1
  else
    gru_log "Remote session, connector, isolated sshd, and /var/lib/get-remote-ui/ cleaned up."
  fi
else
  gru_warn "No --admin-alias known; skipping remote cleanup."
  print_manual_remote_cleanup
  remote_failed=1
fi

# 3. Teardown Cloudflare tunnel on Mac
tunnel_sh="${CF_TUNNEL_SKILL_DIR}/scripts/tunnel.sh"
meta_file="${HOME}/.cloudflared/skill/${GRU_TUNNEL_NAME}/meta.json"
if [[ -f "${meta_file}" ]]; then
  teardown_out="$(sh "${tunnel_sh}" teardown "${GRU_TUNNEL_NAME}" --yes 2>&1)" || gru_warn "tunnel.sh teardown returned non-zero"
  printf '%s\n' "${teardown_out}"
  if grep -qiE 'leftover|manual|dig-or-doh|not deleted|cname' <<< "${teardown_out}"; then
    gru_warn "DNS CNAME may remain in Cloudflare. If so, clean up with:"
    gru_warn "  sh \"${tunnel_sh}\" gc${GRU_ZONE:+ --zone \"${GRU_ZONE}\"} --delete --yes"
  fi
else
  gru_log "No local tunnel state at ${meta_file}; skipping tunnel.sh teardown."
fi

# 4. Remove local Mac SSH block, known_hosts, control socket, and state file
remove_ssh_block

known_hosts="$(gru_known_hosts_path "${GRU_PROVIDER}")"
if [[ -f "${known_hosts}" ]]; then
  rm -f "${known_hosts}"
  gru_log "Removed ${known_hosts}"
fi

ctrl_sock="$(gru_control_socket_path "${GRU_PROVIDER}")"
if [[ -e "${ctrl_sock}" || -S "${ctrl_sock}" ]]; then
  rm -f "${ctrl_sock}"
  gru_log "Removed ${ctrl_sock}"
fi

gru_remove_state "${GRU_PROVIDER}"
gru_log "Removed state file for ${GRU_PROVIDER}"

# 5. Summary of what is kept
gru_log "Kept: installed packages, remote 'xpra' user, /etc/ssh/sshd_xpra.conf, identity key (${GRU_IDENTITY_FILE}), and Cloudflare Access application."

# 6. Billing reminder
gru_warn "The remote runtime is still running and billing. Stop it manually when finished:"
printf '  %s\n' "$(gru_provider_stop_cmd "${GRU_PROVIDER}" "${GRU_ADMIN_ALIAS}")" >&2

if [[ "${remote_failed}" -ne 0 ]]; then
  exit 2
fi
