#!/usr/bin/env bash
# common.sh - Shared flags, state management, binary resolution, and helpers for get-remote-ui.

# Guard against multiple sourcing
if [[ -n "${_GRU_COMMON_SH_LOADED:-}" ]]; then
  return 0
fi
_GRU_COMMON_SH_LOADED=1

GRU_SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export GRU_SCRIPT_DIR
GRU_SKILL_DIR="$(cd -- "${GRU_SCRIPT_DIR}/.." && pwd)"
export GRU_SKILL_DIR
GRU_STATE_DIR="${GRU_STATE_DIR:-${HOME}/.config/get-remote-ui}"

# Parsed / state variables (defaults)
GRU_PROVIDER="${GRU_PROVIDER:-}"
GRU_ADMIN_ALIAS="${GRU_ADMIN_ALIAS:-}"
GRU_SSH_ALIAS="${GRU_SSH_ALIAS:-}"
GRU_ZONE="${GRU_ZONE:-}"
GRU_LABEL="${GRU_LABEL:-}"
GRU_FQDN="${GRU_FQDN:-}"
GRU_TUNNEL_NAME="${GRU_TUNNEL_NAME:-}"
GRU_TUNNEL_ID="${GRU_TUNNEL_ID:-}"
GRU_SSHD_PORT="${GRU_SSHD_PORT:-22022}"
GRU_METRICS_PORT="${GRU_METRICS_PORT:-20241}"
GRU_IDENTITY_FILE="${GRU_IDENTITY_FILE:-}"
GRU_APP_CMD="${GRU_APP_CMD:-}"
GRU_WITH_AUDIO="${GRU_WITH_AUDIO:-0}"
GRU_WITH_WM="${GRU_WITH_WM:-0}"
GRU_RESOLUTION="${GRU_RESOLUTION:-}"
GRU_ACCESS_TEAM="${GRU_ACCESS_TEAM:-}"
GRU_ACCESS_AUD="${GRU_ACCESS_AUD:-}"
GRU_ALLOW_NO_SANDBOX="${GRU_ALLOW_NO_SANDBOX:-0}"
GRU_SANDBOX_STATUS="${GRU_SANDBOX_STATUS:-}"
GRU_VERIFY_FINGERPRINT="${GRU_VERIFY_FINGERPRINT:-0}"
GRU_PREFLIGHT="${GRU_PREFLIGHT:-0}"
GRU_DRY_RUN="${GRU_DRY_RUN:-0}"
GRU_YES="${GRU_YES:-0}"

CF_TUNNEL_SKILL_DIR="${CF_TUNNEL_SKILL_DIR:-${HOME}/.agents/skills/cloudflare-tunnel}"
XPRA_BIN="${XPRA_BIN:-}"
CLOUDFLARED_BIN="${CLOUDFLARED_BIN:-}"

gru_log() {
  printf '[get-remote-ui] %s\n' "$*" >&2
}

gru_warn() {
  printf '[get-remote-ui] WARNING: %s\n' "$*" >&2
}

gru_die() {
  printf '[get-remote-ui] ERROR: %s\n' "$*" >&2
  exit 1
}

gru_b64_encode() {
  printf '%s' "${1:-}" | base64 | tr -d '\r\n'
}

gru_b64_decode() {
  local val="${1:-}"
  [[ -n "$val" ]] || return 0
  if printf '%s' "$val" | base64 --decode >/dev/null 2>&1; then
    printf '%s' "$val" | base64 --decode
  else
    printf '%s' "$val" | base64 -D
  fi
}

gru_print_common_flags() {
  cat <<'EOF'
Common options:
  --provider <name>        Provider: modal, runpod, codespaces, colab, custom
  --admin-alias <alias>    Working admin SSH alias for the runtime
  --zone <zone>            Cloudflare DNS zone (e.g. example.com)
  --label <label>          Tunnel DNS label (default: <provider>-xpra)
  --app-cmd <cmd>          Remote GUI command (default: Chrome preset)
  --with-audio             Enable speaker and microphone forwarding
  --resolution <WxH>       Pin display resolution (default: follow client)
  --with-wm                Install and start openbox window manager
  --sshd-port <port>       Isolated sshd port (default: 22022)
  --identity-file <path>   SSH identity file path
  --access-team <team>     Cloudflare Zero Trust team name (origin enforcement)
  --access-aud <aud>       Cloudflare Access AUD tag (origin enforcement)
  --allow-no-sandbox       Approve Chrome --no-sandbox if user namespaces fail
  --verify-fingerprint     Verify host key fingerprint interactively instead of auto-pinning
  --preflight              Run read-only environment checks (setup_mac.sh)
  --dry-run                Print planned actions without making changes
  --yes, -y                Skip interactive confirmation prompts
  -h, --help               Show this help message
EOF
}

gru_parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --provider)
        [[ $# -ge 2 ]] || gru_die "--provider requires a value"
        GRU_PROVIDER="$2"
        shift 2
        ;;
      --admin-alias)
        [[ $# -ge 2 ]] || gru_die "--admin-alias requires a value"
        GRU_ADMIN_ALIAS="$2"
        shift 2
        ;;
      --zone)
        [[ $# -ge 2 ]] || gru_die "--zone requires a value"
        GRU_ZONE="$2"
        shift 2
        ;;
      --label)
        [[ $# -ge 2 ]] || gru_die "--label requires a value"
        GRU_LABEL="$2"
        shift 2
        ;;
      --app-cmd)
        [[ $# -ge 2 ]] || gru_die "--app-cmd requires a value"
        GRU_APP_CMD="$2"
        shift 2
        ;;
      --with-audio)
        GRU_WITH_AUDIO=1
        shift
        ;;
      --resolution)
        [[ $# -ge 2 ]] || gru_die "--resolution requires a value"
        GRU_RESOLUTION="$2"
        shift 2
        ;;
      --with-wm)
        GRU_WITH_WM=1
        shift
        ;;
      --sshd-port)
        [[ $# -ge 2 ]] || gru_die "--sshd-port requires a value"
        GRU_SSHD_PORT="$2"
        shift 2
        ;;
      --identity-file)
        [[ $# -ge 2 ]] || gru_die "--identity-file requires a value"
        GRU_IDENTITY_FILE="$2"
        shift 2
        ;;
      --access-team)
        [[ $# -ge 2 ]] || gru_die "--access-team requires a value"
        GRU_ACCESS_TEAM="$2"
        shift 2
        ;;
      --access-aud)
        [[ $# -ge 2 ]] || gru_die "--access-aud requires a value"
        GRU_ACCESS_AUD="$2"
        shift 2
        ;;
      --allow-no-sandbox)
        GRU_ALLOW_NO_SANDBOX=1
        shift
        ;;
      --verify-fingerprint)
        GRU_VERIFY_FINGERPRINT=1
        shift
        ;;
      --preflight)
        GRU_PREFLIGHT=1
        shift
        ;;
      --dry-run)
        GRU_DRY_RUN=1
        shift
        ;;
      --yes|-y)
        GRU_YES=1
        shift
        ;;
      -h|--help)
        if declare -F usage >/dev/null 2>&1; then
          usage
        else
          gru_print_common_flags
        fi
        exit 0
        ;;
      *)
        gru_die "Unknown option: $1"
        ;;
    esac
  done
}

gru_validate_provider() {
  case "${GRU_PROVIDER}" in
    modal|runpod|codespaces|colab|custom) ;;
    "")
      gru_die "--provider is required (modal, runpod, codespaces, colab, custom)"
      ;;
    *)
      gru_die "Unsupported provider '${GRU_PROVIDER}'. Expected: modal, runpod, codespaces, colab, custom"
      ;;
  esac
}

gru_resolve_defaults() {
  gru_validate_provider
  if [[ -z "${GRU_LABEL}" ]]; then
    GRU_LABEL="${GRU_PROVIDER}-xpra"
  fi
  if [[ -z "${GRU_SSH_ALIAS}" ]]; then
    GRU_SSH_ALIAS="${GRU_PROVIDER}-xpra"
  fi
  if [[ -z "${GRU_TUNNEL_NAME}" ]]; then
    GRU_TUNNEL_NAME="skill-${GRU_LABEL}"
  fi
  if [[ -n "${GRU_ZONE}" && -z "${GRU_FQDN}" ]]; then
    GRU_FQDN="${GRU_LABEL}.${GRU_ZONE}"
  fi
  if [[ -z "${GRU_IDENTITY_FILE}" ]]; then
    if [[ -f "${HOME}/.ssh/id_ed25519_colab_xpra" ]]; then
      GRU_IDENTITY_FILE="${HOME}/.ssh/id_ed25519_colab_xpra"
    else
      GRU_IDENTITY_FILE="${HOME}/.ssh/id_ed25519_${GRU_PROVIDER}_xpra"
    fi
  fi
  if [[ -z "${GRU_SSHD_PORT}" ]]; then
    GRU_SSHD_PORT="22022"
  fi
  if [[ -z "${GRU_METRICS_PORT}" ]]; then
    GRU_METRICS_PORT="20241"
  fi
}

gru_check_cf_tunnel_skill() {
  local cf_dir="${CF_TUNNEL_SKILL_DIR}"
  local tunnel_sh="${cf_dir}/scripts/tunnel.sh"
  local preflight_sh="${cf_dir}/scripts/preflight.sh"
  local verify_sh="${cf_dir}/scripts/verify.sh"

  if [[ ! -d "${cf_dir}" || ! -f "${tunnel_sh}" || ! -f "${preflight_sh}" || ! -f "${verify_sh}" ]]; then
    gru_die "cloudflare-tunnel skill not found at '${cf_dir}'. Install it (e.g. npx skills add cloudflare-tunnel) or set CF_TUNNEL_SKILL_DIR."
  fi

  local sym
  for sym in plan create route config teardown --access-aud --access-team; do
    if ! grep -Fq -- "${sym}" "${tunnel_sh}"; then
      gru_die "cloudflare-tunnel at '${cf_dir}' is missing expected interface '${sym}' in scripts/tunnel.sh"
    fi
  done
}

gru_resolve_xpra_bin() {
  if [[ -n "${XPRA_BIN}" ]]; then
    [[ -x "${XPRA_BIN}" ]] || gru_die "XPRA_BIN='${XPRA_BIN}' is not executable"
    return 0
  fi
  if [[ -x "/Applications/Xpra.app/Contents/MacOS/Xpra" ]]; then
    XPRA_BIN="/Applications/Xpra.app/Contents/MacOS/Xpra"
    return 0
  fi
  if XPRA_BIN="$(command -v xpra 2>/dev/null || command -v Xpra 2>/dev/null)"; then
    return 0
  fi
  gru_die "Xpra binary not found. Install Xpra 7.x in /Applications/Xpra.app or set XPRA_BIN."
}

gru_resolve_cloudflared_bin() {
  if [[ -n "${CLOUDFLARED_BIN}" ]]; then
    [[ -x "${CLOUDFLARED_BIN}" ]] || gru_die "CLOUDFLARED_BIN='${CLOUDFLARED_BIN}' is not executable"
    return 0
  fi
  if CLOUDFLARED_BIN="$(command -v cloudflared 2>/dev/null)"; then
    return 0
  fi
  gru_die "cloudflared not found in PATH. Install it (e.g. brew install cloudflared)."
}

gru_state_path() {
  local provider="${1:-${GRU_PROVIDER}}"
  [[ -n "$provider" ]] || gru_die "Provider name required for state path"
  printf '%s/%s.env\n' "${GRU_STATE_DIR}" "${provider}"
}

gru_load_state() {
  local provider="${1:-${GRU_PROVIDER}}"
  local state_file
  state_file="$(gru_state_path "${provider}")"
  [[ -f "${state_file}" ]] || return 1

  local line key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    case "$key" in
      GRU_PROVIDER|GRU_ADMIN_ALIAS|GRU_SSH_ALIAS|GRU_ZONE|GRU_LABEL|GRU_FQDN|\
      GRU_TUNNEL_NAME|GRU_TUNNEL_ID|GRU_SSHD_PORT|GRU_METRICS_PORT|GRU_IDENTITY_FILE|\
      GRU_APP_CMD|GRU_WITH_AUDIO|GRU_WITH_WM|GRU_RESOLUTION|GRU_ACCESS_TEAM|\
      GRU_ACCESS_AUD|GRU_ALLOW_NO_SANDBOX|GRU_SANDBOX_STATUS|GRU_VERIFY_FINGERPRINT)
        printf -v "$key" '%s' "$(gru_b64_decode "$val")"
        ;;
    esac
  done < "${state_file}"
  return 0
}

gru_save_state() {
  local provider="${1:-${GRU_PROVIDER}}"
  gru_resolve_defaults
  mkdir -p "${GRU_STATE_DIR}"
  chmod 0700 "${GRU_STATE_DIR}" 2>/dev/null || true

  local state_file tmp_file
  state_file="$(gru_state_path "${provider}")"
  tmp_file="${state_file}.tmp.$$"

  (
    umask 077
    {
      printf '# get-remote-ui state for %s (values base64-encoded; no credentials)\n' "${provider}"
      local key val
      for key in \
        GRU_PROVIDER GRU_ADMIN_ALIAS GRU_SSH_ALIAS GRU_ZONE GRU_LABEL GRU_FQDN \
        GRU_TUNNEL_NAME GRU_TUNNEL_ID GRU_SSHD_PORT GRU_METRICS_PORT GRU_IDENTITY_FILE \
        GRU_APP_CMD GRU_WITH_AUDIO GRU_WITH_WM GRU_RESOLUTION GRU_ACCESS_TEAM \
        GRU_ACCESS_AUD GRU_ALLOW_NO_SANDBOX GRU_SANDBOX_STATUS GRU_VERIFY_FINGERPRINT; do
        val="${!key:-}"
        printf '%s=%s\n' "${key}" "$(gru_b64_encode "${val}")"
      done
    } > "${tmp_file}"
    chmod 0600 "${tmp_file}"
    mv -f "${tmp_file}" "${state_file}"
  )
}

gru_remove_state() {
  local provider="${1:-${GRU_PROVIDER}}"
  local state_file
  state_file="$(gru_state_path "${provider}")"
  rm -f "${state_file}"
}

gru_known_hosts_path() {
  local provider="${1:-${GRU_PROVIDER}}"
  printf '%s/.ssh/known_hosts_%s_xpra\n' "${HOME}" "${provider}"
}

gru_control_socket_path() {
  local provider="${1:-${GRU_PROVIDER}}"
  printf '%s/.ssh/cm-%s-xpra\n' "${HOME}" "${provider}"
}

gru_provider_stop_cmd() {
  local provider="${1:-${GRU_PROVIDER}}"
  local alias="${2:-${GRU_ADMIN_ALIAS}}"
  case "$provider" in
    modal)
      printf 'modal app stop <app-id>  # or stop the modal-deploy-ssh session\n'
      ;;
    runpod)
      printf 'runpodctl stop pod <pod-id>\n'
      ;;
    codespaces)
      printf 'gh cs stop -c <codespace-name>\n'
      ;;
    colab)
      printf 'Runtime -> Disconnect and delete runtime (in Colab UI)\n'
      ;;
    *)
      printf 'Stop the remote instance via your provider CLI/UI (admin alias: %s)\n' "${alias:-unknown}"
      ;;
  esac
}
