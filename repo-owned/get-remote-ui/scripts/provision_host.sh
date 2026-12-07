#!/usr/bin/env bash
# provision_host.sh - Transfer tunnel credentials/config and stream remote_provision.sh
# over the provider's admin SSH alias, then pin the isolated sshd host key on Mac.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/common.sh"

usage() {
  cat <<'EOF'
Usage: provision_host.sh --provider <name> [--admin-alias <alias>] [--zone <zone>] [options]

Transfers the per-tunnel credential and rewritten config.yml to the runtime,
streams scripts/lib/remote_provision.sh over the admin SSH alias, and pins
the isolated sshd ed25519 host key into ~/.ssh/known_hosts_<provider>_xpra.

EOF
  gru_print_common_flags
}

rewrite_remote_config() {
  local src_cfg="$1"
  local dst_cfg="$2"
  local metrics_port="$3"
  awk -v mport="${metrics_port}" '
    /^credentials-file:/ { print "credentials-file: /var/lib/get-remote-ui/tunnel/credentials.json"; next }
    /^metrics:/ { print "metrics: 127.0.0.1:" mport; next }
    { print }
  ' "${src_cfg}" > "${dst_cfg}"
}

json_field() {
  local json="$1"
  local field="$2"
  if command -v jq >/dev/null 2>&1; then
    printf '%s\n' "${json}" | jq -r --arg f "${field}" '.[$f] // empty'
  else
    python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); v=d.get(sys.argv[1],""); print("" if v is None else (str(v).lower() if isinstance(v,bool) else v))' "${field}" <<< "${json}"
  fi
}

report_tunnel_failure_context() {
  local meta_file="$1"
  local tunnel_name="$2"
  gru_warn "Remote provisioning failed after tunnel '${tunnel_name}' was created."
  if [[ -f "${meta_file}" ]]; then
    local steps=""
    if command -v jq >/dev/null 2>&1; then
      steps="$(jq -r '(.steps // []) | join(", ")' "${meta_file}" 2>/dev/null || true)"
    fi
    if [[ -n "${steps}" ]]; then
      gru_warn "Completed tunnel steps in meta.json: ${steps}"
    fi
  fi
  gru_warn "Tunnel and DNS record were NOT deleted automatically. To tear down, run:"
  gru_warn "  sh \"${CF_TUNNEL_SKILL_DIR}/scripts/tunnel.sh\" teardown \"${tunnel_name}\" --yes"
}

main() {
  gru_parse_args "$@"
  gru_validate_provider
  gru_load_state "${GRU_PROVIDER}" || true
  # Re-apply CLI flags so they override saved state
  gru_parse_args "$@"
  gru_resolve_defaults

  [[ -n "${GRU_ADMIN_ALIAS}" ]] || gru_die "--admin-alias is required"
  [[ -n "${GRU_FQDN}" ]] || gru_die "--zone (or saved FQDN) is required"

  gru_check_cf_tunnel_skill

  local cf_tunnel_dir="${HOME}/.cloudflared/skill/${GRU_TUNNEL_NAME}"
  local local_cfg="${cf_tunnel_dir}/config.yml"
  local local_cred="${cf_tunnel_dir}/credentials.json"
  local local_meta="${cf_tunnel_dir}/meta.json"

  [[ -f "${local_cfg}" ]] || gru_die "Missing ${local_cfg}. Run setup_mac.sh first."
  [[ -f "${local_cred}" ]] || gru_die "Missing ${local_cred}. Run setup_mac.sh first."

  local pubkey_file="${GRU_IDENTITY_FILE}.pub"
  if [[ ! -f "${pubkey_file}" ]]; then
    if [[ "${GRU_DRY_RUN}" == "1" ]]; then
      gru_log "[dry-run] Would generate SSH keypair at ${GRU_IDENTITY_FILE}"
      pubkey_file=""
    else
      gru_log "Generating SSH identity key at ${GRU_IDENTITY_FILE}..."
      mkdir -p "$(dirname -- "${GRU_IDENTITY_FILE}")"
      chmod 0700 "$(dirname -- "${GRU_IDENTITY_FILE}")"
      ssh-keygen -t ed25519 -f "${GRU_IDENTITY_FILE}" -N "" -C "get-remote-ui-${GRU_PROVIDER}" >&2
    fi
  fi

  local tmpl_file="${GRU_SKILL_DIR}/assets/sshd_xpra.conf.tmpl"
  local remote_prov_file="${GRU_SCRIPT_DIR}/lib/remote_provision.sh"
  local run_tunnel_file="${GRU_SCRIPT_DIR}/lib/run_tunnel.sh"
  [[ -f "${tmpl_file}" ]] || gru_die "Missing template: ${tmpl_file}"
  [[ -f "${remote_prov_file}" ]] || gru_die "Missing remote payload: ${remote_prov_file}"
  [[ -f "${run_tunnel_file}" ]] || gru_die "Missing tunnel supervisor: ${run_tunnel_file}"

  if [[ "${GRU_DRY_RUN}" == "1" ]]; then
    gru_log "[dry-run] Would rewrite ${local_cfg} (credentials-file -> /var/lib/get-remote-ui/tunnel/credentials.json, metrics -> 127.0.0.1:${GRU_METRICS_PORT})"
    gru_log "[dry-run] Would transfer config.yml and credentials.json via tar over ssh ${GRU_ADMIN_ALIAS}"
    gru_log "[dry-run] Would stream ${remote_prov_file} over ssh ${GRU_ADMIN_ALIAS}"
    gru_log "[dry-run] Would pin ssh-ed25519 host key into $(gru_known_hosts_path)"
    return 0
  fi

  local pubkey_content
  pubkey_content="$(tr -d '\r\n' < "${pubkey_file}")"
  local tmpl_content
  tmpl_content="$(cat "${tmpl_file}")"
  local run_tunnel_content
  run_tunnel_content="$(cat "${run_tunnel_file}")"

  local stage_dir
  stage_dir="$(mktemp -d)"
  chmod 0700 "${stage_dir}"
  trap 'rm -rf "${stage_dir:-}"' EXIT

  rewrite_remote_config "${local_cfg}" "${stage_dir}/config.yml" "${GRU_METRICS_PORT}"
  if grep -q '/Users/' "${stage_dir}/config.yml"; then
    gru_die "Rewritten config.yml still contains a /Users/ path"
  fi
  cp "${local_cred}" "${stage_dir}/credentials.json"
  chmod 0600 "${stage_dir}/credentials.json"

  # Safety Rule 5: never enable set -x or print anything while transferring credentials.json
  if ! tar -C "${stage_dir}" -cf - config.yml credentials.json | \
    ssh "${GRU_ADMIN_ALIAS}" 'SUDO=""; [ "$(id -u)" -eq 0 ] || SUDO="sudo -n"; $SUDO mkdir -p /var/lib/get-remote-ui/tunnel && $SUDO chmod 0700 /var/lib/get-remote-ui/tunnel && $SUDO tar -xf - -C /var/lib/get-remote-ui/tunnel && $SUDO chmod 0600 /var/lib/get-remote-ui/tunnel/credentials.json'; then
    report_tunnel_failure_context "${local_meta}" "${GRU_TUNNEL_NAME}"
    exit 1
  fi

  local b64_provider b64_fqdn b64_tunnel b64_port b64_mport b64_app b64_audio b64_wm b64_res b64_nosandbox b64_pub b64_tmpl b64_runtunnel
  b64_provider="$(gru_b64_encode "${GRU_PROVIDER}")"
  b64_fqdn="$(gru_b64_encode "${GRU_FQDN}")"
  b64_tunnel="$(gru_b64_encode "${GRU_TUNNEL_NAME}")"
  b64_port="$(gru_b64_encode "${GRU_SSHD_PORT}")"
  b64_mport="$(gru_b64_encode "${GRU_METRICS_PORT}")"
  b64_app="$(gru_b64_encode "${GRU_APP_CMD}")"
  b64_audio="$(gru_b64_encode "${GRU_WITH_AUDIO}")"
  b64_wm="$(gru_b64_encode "${GRU_WITH_WM}")"
  b64_res="$(gru_b64_encode "${GRU_RESOLUTION}")"
  b64_nosandbox="$(gru_b64_encode "${GRU_ALLOW_NO_SANDBOX}")"
  b64_pub="$(gru_b64_encode "${pubkey_content}")"
  b64_tmpl="$(gru_b64_encode "${tmpl_content}")"
  b64_runtunnel="$(gru_b64_encode "${run_tunnel_content}")"

  local remote_cmd
  remote_cmd="env \
GRU_PROVIDER_B64=${b64_provider} \
GRU_FQDN_B64=${b64_fqdn} \
GRU_TUNNEL_NAME_B64=${b64_tunnel} \
GRU_SSHD_PORT_B64=${b64_port} \
GRU_METRICS_PORT_B64=${b64_mport} \
GRU_APP_CMD_B64=${b64_app} \
GRU_WITH_AUDIO_B64=${b64_audio} \
GRU_WITH_WM_B64=${b64_wm} \
GRU_RESOLUTION_B64=${b64_res} \
GRU_ALLOW_NO_SANDBOX_B64=${b64_nosandbox} \
GRU_PUBKEY_B64=${b64_pub} \
GRU_SSHD_TMPL_B64=${b64_tmpl} \
GRU_RUN_TUNNEL_B64=${b64_runtunnel} \
bash -s"

  local stdout_output rc=0
  # shellcheck disable=SC2029
  stdout_output="$(ssh "${GRU_ADMIN_ALIAS}" "${remote_cmd}" < "${remote_prov_file}")" || rc=$?
  if [[ "${rc}" -ne 0 ]]; then
    report_tunnel_failure_context "${local_meta}" "${GRU_TUNNEL_NAME}"
    exit "${rc}"
  fi

  local handoff_json
  handoff_json="$(printf '%s\n' "${stdout_output}" | tail -n1)"
  [[ -n "${handoff_json}" ]] || gru_die "Remote provisioner produced no JSON handoff on stdout."

  local host_pub host_sha sandbox_status
  host_pub="$(json_field "${handoff_json}" "ssh_host_ed25519_pub")"
  host_sha="$(json_field "${handoff_json}" "ssh_host_ed25519_sha256")"
  sandbox_status="$(json_field "${handoff_json}" "sandbox_status")"

  [[ -n "${host_pub}" ]] || gru_die "Missing ssh_host_ed25519_pub in handoff JSON: ${handoff_json}"

  local known_hosts
  known_hosts="$(gru_known_hosts_path "${GRU_PROVIDER}")"
  mkdir -p "$(dirname -- "${known_hosts}")"

  if [[ "${GRU_VERIFY_FINGERPRINT}" == "1" ]]; then
    gru_log "Remote host ed25519 fingerprint: ${host_sha}"
    if [[ "${GRU_YES}" != "1" ]]; then
      local reply=""
      printf 'Accept and pin this host key for %s? [y/N] ' "${GRU_FQDN}" >&2
      read -r reply
      case "${reply}" in
        y|Y|yes|YES) ;;
        *) gru_die "Host key fingerprint rejected by user." ;;
      esac
    fi
  fi

  (
    umask 077
    printf '%s ssh-ed25519 %s\n' "${GRU_FQDN}" "${host_pub}" > "${known_hosts}"
    chmod 0600 "${known_hosts}"
  )
  gru_log "Pinned host key (${host_sha}) to ${known_hosts}"

  if [[ -n "${sandbox_status}" ]]; then
    # shellcheck disable=SC2034
    GRU_SANDBOX_STATUS="${sandbox_status}"
  fi
  gru_save_state "${GRU_PROVIDER}"

  printf '%s\n' "${handoff_json}"
}

main "$@"
