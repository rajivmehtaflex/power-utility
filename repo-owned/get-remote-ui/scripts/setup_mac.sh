#!/usr/bin/env bash
# setup_mac.sh - Mac preflight, SSH alias management, and Cloudflare tunnel setup for get-remote-ui.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/common.sh"

usage() {
  cat <<'EOF'
Usage:
  setup_mac.sh --preflight [--provider <name>] [--admin-alias <alias>]
  setup_mac.sh --provider <name> --admin-alias <alias> --zone <zone> [options]

EOF
  gru_print_common_flags
}

# Pre-scan --provider so saved state can be loaded before CLI overrides.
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
gru_check_cf_tunnel_skill

run_preflight() {
  local preflight_sh="${CF_TUNNEL_SKILL_DIR}/scripts/preflight.sh"
  local out rc=0
  out="$(sh "${preflight_sh}" 2>&1)" || rc=$?
  printf '%s\n' "${out}"

  case "${rc}" in
    0)
      if ! grep -q 'READY' <<< "${out}"; then
        gru_die "cloudflare-tunnel preflight exited 0 but did not report READY"
      fi
      ;;
    10)
      gru_die "Preflight failed (exit 10): cloudflared is missing. Install it (e.g. brew install cloudflared)."
      ;;
    11)
      gru_die "Preflight failed (exit 11): Cloudflare not authenticated (cert.pem missing/bad mode or cloudflared tunnel list failed). Run 'cloudflared tunnel login'."
      ;;
    12)
      gru_die "Preflight failed (exit 12): unsupported OS."
      ;;
    *)
      gru_die "Preflight failed (exit ${rc})."
      ;;
  esac

  if grep -q 'dns_backend: dig-or-doh' <<< "${out}"; then
    gru_warn "dns_backend is dig-or-doh; teardown will leave the DNS CNAME behind unless cf CLI or CLOUDFLARE_API_TOKEN is configured."
  fi

  gru_resolve_xpra_bin
  gru_log "xpra: ${XPRA_BIN}"

  gru_resolve_cloudflared_bin
  gru_log "cloudflared: ${CLOUDFLARED_BIN}"

  if [[ -n "${GRU_PROVIDER}" ]]; then
    gru_resolve_defaults
    if [[ -f "${GRU_IDENTITY_FILE}" ]]; then
      gru_log "identity_file: ${GRU_IDENTITY_FILE} (present)"
    else
      gru_log "identity_file: ${GRU_IDENTITY_FILE} (will be generated during setup)"
    fi
  fi

  if [[ -n "${GRU_ADMIN_ALIAS}" ]]; then
    if ssh -G "${GRU_ADMIN_ALIAS}" >/dev/null 2>&1; then
      gru_log "admin_alias: ${GRU_ADMIN_ALIAS} (resolves)"
    else
      gru_die "Admin SSH alias '${GRU_ADMIN_ALIAS}' does not resolve via 'ssh -G'"
    fi
  fi

  gru_log "Preflight READY"
}

if [[ "${GRU_PREFLIGHT}" == "1" ]]; then
  run_preflight
  exit 0
fi

gru_resolve_defaults
[[ -n "${GRU_ADMIN_ALIAS}" ]] || gru_die "--admin-alias is required"
[[ -n "${GRU_ZONE}" ]] || gru_die "--zone is required"

if [[ "${GRU_DRY_RUN}" == "1" ]]; then
  if ! gru_resolve_cloudflared_bin 2>/dev/null; then
    CLOUDFLARED_BIN="cloudflared"
  fi
else
  run_preflight
  if ! ssh -G "${GRU_ADMIN_ALIAS}" >/dev/null 2>&1; then
    gru_die "Admin SSH alias '${GRU_ADMIN_ALIAS}' does not resolve via 'ssh -G'"
  fi
fi

strict_host_key="yes"
if [[ "${GRU_VERIFY_FINGERPRINT}" == "1" ]]; then
  strict_host_key="ask"
fi

build_ssh_block() {
  cat <<EOF
# BEGIN get-remote-ui: ${GRU_SSH_ALIAS}
Host ${GRU_SSH_ALIAS}
    HostName ${GRU_FQDN}
    User xpra
    IdentityFile ${GRU_IDENTITY_FILE}
    IdentitiesOnly yes
    ProxyCommand ${CLOUDFLARED_BIN} access ssh --hostname %h
    UserKnownHostsFile ~/.ssh/known_hosts_${GRU_PROVIDER}_xpra
    StrictHostKeyChecking ${strict_host_key}
    HostKeyAlgorithms ssh-ed25519
    ControlMaster auto
    ControlPath ~/.ssh/cm-${GRU_PROVIDER}-xpra
    ServerAliveInterval 30
    ServerAliveCountMax 3
# END get-remote-ui: ${GRU_SSH_ALIAS}
EOF
}

write_ssh_block() {
  local ssh_dir="${HOME}/.ssh"
  local ssh_config="${ssh_dir}/config"
  local begin_marker="# BEGIN get-remote-ui: ${GRU_SSH_ALIAS}"
  local end_marker="# END get-remote-ui: ${GRU_SSH_ALIAS}"

  mkdir -p "${ssh_dir}"
  chmod 0700 "${ssh_dir}" 2>/dev/null || true

  local orig_mode="600"
  if [[ -f "${ssh_config}" ]]; then
    if stat -f '%Lp' "${ssh_config}" >/dev/null 2>&1; then
      orig_mode="$(stat -f '%Lp' "${ssh_config}")"
    elif stat -c '%a' "${ssh_config}" >/dev/null 2>&1; then
      orig_mode="$(stat -c '%a' "${ssh_config}")"
    fi
    local ts
    ts="$(date +%Y%m%d%H%M%S)"
    cp -p "${ssh_config}" "${ssh_config}.bak.${ts}"
  fi

  local tmp_file
  tmp_file="$(mktemp "${ssh_config}.tmp.XXXXXX")"
  if [[ -f "${ssh_config}" ]]; then
    awk -v b="${begin_marker}" -v e="${end_marker}" '
      $0 == b { skip = 1; next }
      $0 == e { skip = 0; next }
      !skip { print }
    ' "${ssh_config}" > "${tmp_file}"
    # Trim trailing blank lines so appending stays tidy
    if [[ -s "${tmp_file}" ]]; then
      python3 -c '
import sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    text = f.read().rstrip("\n")
with open(p, "w", encoding="utf-8") as f:
    if text:
        f.write(text + "\n\n")
' "${tmp_file}" 2>/dev/null || printf '\n' >> "${tmp_file}"
    fi
  fi

  build_ssh_block >> "${tmp_file}"
  chmod "${orig_mode}" "${tmp_file}"
  mv -f "${tmp_file}" "${ssh_config}"
  gru_log "Updated ${ssh_config} with Host ${GRU_SSH_ALIAS}"
}

read_meta_tunnel_id() {
  local meta_file="$1"
  [[ -f "${meta_file}" ]] || return 1
  if command -v jq >/dev/null 2>&1; then
    jq -r '.tunnel_id // empty' "${meta_file}" 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys,json; d=json.load(open(sys.argv[1])); v=d.get("tunnel_id",""); print("" if v is None else v)' "${meta_file}" 2>/dev/null
  else
    return 1
  fi
}

print_tunnel_failure_hint() {
  local meta_file="${HOME}/.cloudflared/skill/${GRU_TUNNEL_NAME}/meta.json"
  if [[ -f "${meta_file}" ]]; then
    local steps=""
    if command -v jq >/dev/null 2>&1; then
      steps="$(jq -r '(.steps_done // []) | join(", ")' "${meta_file}" 2>/dev/null || true)"
    elif command -v python3 >/dev/null 2>&1; then
      steps="$(python3 -c 'import sys,json; d=json.load(open(sys.argv[1])); print(", ".join(d.get("steps_done") or []))' "${meta_file}" 2>/dev/null || true)"
    fi
    gru_warn "Tunnel setup failed. Completed steps in meta.json: ${steps:-none}"
    gru_warn "To remove the partial tunnel, run:"
    gru_warn "  sh \"${CF_TUNNEL_SKILL_DIR}/scripts/tunnel.sh\" teardown \"${GRU_TUNNEL_NAME}\" --yes"
  fi
}

tunnel_sh="${CF_TUNNEL_SKILL_DIR}/scripts/tunnel.sh"
meta_file="${HOME}/.cloudflared/skill/${GRU_TUNNEL_NAME}/meta.json"
existing_tunnel_id="$(read_meta_tunnel_id "${meta_file}" || true)"

config_args=(
  config "${GRU_TUNNEL_NAME}"
  --url "ssh://127.0.0.1:${GRU_SSHD_PORT}"
)
if [[ -n "${GRU_ACCESS_AUD}" || -n "${GRU_ACCESS_TEAM}" ]]; then
  if [[ -z "${GRU_ACCESS_AUD}" || -z "${GRU_ACCESS_TEAM}" ]]; then
    gru_die "Both --access-aud and --access-team must be provided together for origin-side Access enforcement"
  fi
  config_args+=(--access-aud "${GRU_ACCESS_AUD}" --access-team "${GRU_ACCESS_TEAM}")
fi

if [[ "${GRU_DRY_RUN}" == "1" ]]; then
  printf '[dry-run] SSH block for %s/.ssh/config:\n' "${HOME}"
  build_ssh_block
  printf '\n'
  if [[ ! -f "${GRU_IDENTITY_FILE}" ]]; then
    printf '[dry-run] ssh-keygen -t ed25519 -N "" -f "%s"\n' "${GRU_IDENTITY_FILE}"
  fi
  if [[ -n "${existing_tunnel_id}" ]]; then
    printf '[dry-run] Reusing existing tunnel %s (tunnel_id=%s); skipping plan/create/route\n' "${GRU_TUNNEL_NAME}" "${existing_tunnel_id}"
  else
    printf '[dry-run] sh "%s" plan "%s" "%s" --url "ssh://127.0.0.1:%s"\n' "${tunnel_sh}" "${GRU_LABEL}" "${GRU_ZONE}" "${GRU_SSHD_PORT}"
    printf '[dry-run] sh "%s" create "%s"\n' "${tunnel_sh}" "${GRU_TUNNEL_NAME}"
    printf '[dry-run] sh "%s" route "%s"\n' "${tunnel_sh}" "${GRU_TUNNEL_NAME}"
  fi
  printf '[dry-run] sh "%s"' "${tunnel_sh}"
  printf ' "%s"' "${config_args[@]}"
  printf '\n'
  exit 0
fi

# Generate identity key if missing
if [[ ! -f "${GRU_IDENTITY_FILE}" ]]; then
  mkdir -p "$(dirname -- "${GRU_IDENTITY_FILE}")"
  chmod 0700 "$(dirname -- "${GRU_IDENTITY_FILE}")" 2>/dev/null || true
  ssh-keygen -t ed25519 -N "" -f "${GRU_IDENTITY_FILE}"
  gru_log "Generated SSH identity key ${GRU_IDENTITY_FILE}"
fi

write_ssh_block

trap 'print_tunnel_failure_hint' ERR

if [[ -n "${existing_tunnel_id}" ]]; then
  gru_log "Reusing existing tunnel ${GRU_TUNNEL_NAME} (tunnel_id=${existing_tunnel_id})"
else
  sh "${tunnel_sh}" plan "${GRU_LABEL}" "${GRU_ZONE}" --url "ssh://127.0.0.1:${GRU_SSHD_PORT}"

  if [[ "${GRU_YES}" != "1" ]]; then
    printf 'Proceed with creating and routing tunnel %s (%s -> ssh://127.0.0.1:%s)? [y/N] ' \
      "${GRU_TUNNEL_NAME}" "${GRU_FQDN}" "${GRU_SSHD_PORT}" >&2
    read -r reply
    case "${reply}" in
      y|Y|yes|YES) ;;
      *) gru_die "Aborted by user after tunnel plan." ;;
    esac
  fi

  sh "${tunnel_sh}" create "${GRU_TUNNEL_NAME}"
  sh "${tunnel_sh}" route "${GRU_TUNNEL_NAME}"
fi

sh "${tunnel_sh}" "${config_args[@]}"

trap - ERR

GRU_TUNNEL_ID="$(read_meta_tunnel_id "${meta_file}" || true)"
export GRU_TUNNEL_ID
gru_save_state "${GRU_PROVIDER}"
gru_log "Mac setup complete for ${GRU_PROVIDER} (${GRU_FQDN}, tunnel=${GRU_TUNNEL_NAME})"
