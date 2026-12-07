#!/usr/bin/env bash
# run_tests.sh - Automated offline stub tests for get-remote-ui (Section 8).
# Uses fake ssh, cloudflared, xpra, and cloudflare-tunnel scripts on PATH; no network.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd -- "${SCRIPT_DIR}/../.." && pwd)"
SCRIPTS_DIR="${SKILL_DIR}/scripts"

PASS_COUNT=0
FAIL_COUNT=0

pass() {
  printf 'PASS: %s\n' "$1"
  PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  FAIL_COUNT=$((FAIL_COUNT + 1))
}

assert_eq() {
  local expected="$1"
  local actual="$2"
  local msg="$3"
  if [[ "${expected}" == "${actual}" ]]; then
    pass "${msg}"
  else
    fail "${msg} (expected='${expected}', actual='${actual}')"
  fi
}

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "${TMP_ROOT}"' EXIT

FAKE_HOME="${TMP_ROOT}/home"
FAKE_BIN="${TMP_ROOT}/bin"
FAKE_CF_DIR="${TMP_ROOT}/cf-tunnel"
REMOTE_TUNNEL_DIR="${TMP_ROOT}/remote_tunnel"
LOG_DIR="${TMP_ROOT}/logs"

mkdir -p "${FAKE_HOME}/.ssh" "${FAKE_HOME}/.cloudflared/skill" "${FAKE_BIN}" "${FAKE_CF_DIR}/scripts" "${REMOTE_TUNNEL_DIR}" "${LOG_DIR}"

# Create a fake ssh-ed25519 identity keypair so ssh-keygen is not needed
printf 'FAKE_PRIVATE_KEY\n' > "${FAKE_HOME}/.ssh/id_ed25519_modal_xpra"
chmod 0600 "${FAKE_HOME}/.ssh/id_ed25519_modal_xpra"
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFakeTestKey test@mac\n' > "${FAKE_HOME}/.ssh/id_ed25519_modal_xpra.pub"

# Fake binaries on PATH
cat > "${FAKE_BIN}/cloudflared" <<'EOF'
#!/usr/bin/env bash
echo "cloudflared version 2026.12.0"
exit 0
EOF
chmod +x "${FAKE_BIN}/cloudflared"

cat > "${FAKE_BIN}/xpra" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  --version)
    echo "xpra v7.0.2"
    ;;
  attach)
    sleep 1
    ;;
  screenshot)
    touch "${2:-/tmp/fake.png}"
    ;;
  *)
    ;;
esac
exit 0
EOF
chmod +x "${FAKE_BIN}/xpra"

cat > "${FAKE_BIN}/ssh" <<'EOF'
#!/usr/bin/env bash
set -eu
args="$*"
if [[ "${1:-}" == "-G" ]]; then
  echo "hostname 127.0.0.1"
  exit 0
fi
if [[ "${1:-}" == "-O" ]]; then
  if [[ "${2:-}" == "check" ]]; then
    exit 0
  fi
  exit 0
fi
if [[ "${args}" == *"tar -xf - -C /var/lib/get-remote-ui/tunnel"* ]]; then
  tar -xf - -C "${TEST_REMOTE_TUNNEL_DIR}"
  exit 0
fi
if [[ "${args}" == *"bash -s"* ]]; then
  cat >/dev/null
  echo '{"provider":"modal","fqdn":"modal-xpra.example.com","tunnel":"skill-modal-xpra","sshd_port":22022,"metrics_port":20241,"display":":100","xpra_version":"7.0","xpra_major_version":"7","ssh_host_ed25519_sha256":"SHA256:FakeTestFingerprint","ssh_host_ed25519_pub":"AAAAC3NzaC1lZDI1NTE5AAAAIFakeHostPubKey","sandbox_status":"ok","audio":false,"session_live":true,"tunnel_ready":true}'
  exit 0
fi
if [[ "${args}" == *"xpra list"* ]]; then
  echo "Found the following xpra sessions:"
  echo "	LIVE session at :100"
  exit 0
fi
if [[ "${args}" == *"xpra version"* ]]; then
  echo "7.0"
  exit 0
fi
exit 0
EOF
chmod +x "${FAKE_BIN}/ssh"

# Fake cloudflare-tunnel skill scripts
cat > "${FAKE_CF_DIR}/scripts/preflight.sh" <<'EOF'
#!/usr/bin/env sh
echo "dns_backend: cf-cli"
echo "READY"
exit 0
EOF
chmod +x "${FAKE_CF_DIR}/scripts/preflight.sh"

cat > "${FAKE_CF_DIR}/scripts/tunnel.sh" <<'EOF'
#!/usr/bin/env sh
# Supported interface: plan create route config teardown --access-aud --access-team
set -eu
cmd="${1:-}"
shift || true
echo "${cmd} $*" >> "${TEST_TUNNEL_LOG}"
case "${cmd}" in
  plan)
    label="$1"
    zone="$2"
    tname="skill-${label}"
    tdir="${HOME}/.cloudflared/skill/${tname}"
    mkdir -p "${tdir}"
    printf '{"tunnel_name":"%s","fqdn":"%s.%s","steps_done":["plan"]}\n' "${tname}" "${label}" "${zone}" > "${tdir}/meta.json"
    ;;
  create)
    tname="$1"
    tdir="${HOME}/.cloudflared/skill/${tname}"
    if [ ! -f "${tdir}/meta.json" ]; then
      echo "tunnel not found: run plan first" >&2
      exit 1
    fi
    printf '{"tunnel_id":"11111111-2222-3333-4444-555555555555","AccountTag":"fake"}\n' > "${tdir}/credentials.json"
    printf '{"tunnel_name":"%s","tunnel_id":"11111111-2222-3333-4444-555555555555","steps_done":["plan","create"]}\n' "${tname}" > "${tdir}/meta.json"
    ;;
  route)
    ;;
  config)
    tname="$1"
    tdir="${HOME}/.cloudflared/skill/${tname}"
    cat > "${tdir}/config.yml" <<YAML
tunnel: 11111111-2222-3333-4444-555555555555
credentials-file: /Users/testuser/.cloudflared/skill/${tname}/credentials.json
metrics: 127.0.0.1:49152
ingress:
  - hostname: modal-xpra.example.com
    service: ssh://127.0.0.1:22022
  - service: http_status:404
YAML
    ;;
  teardown)
    tname="$1"
    rm -rf "${HOME}/.cloudflared/skill/${tname}"
    ;;
esac
exit 0
EOF
chmod +x "${FAKE_CF_DIR}/scripts/tunnel.sh"

cat > "${FAKE_CF_DIR}/scripts/verify.sh" <<'EOF'
#!/usr/bin/env sh
if [ "${TEST_ACCESS_FAIL:-0}" = "1" ]; then
  echo "FAIL: no Cloudflare Access protection detected" >&2
  exit 1
fi
echo "PASS: Cloudflare Access verified"
exit 0
EOF
chmod +x "${FAKE_CF_DIR}/scripts/verify.sh"

export HOME="${FAKE_HOME}"
export PATH="${FAKE_BIN}:${PATH}"
export CF_TUNNEL_SKILL_DIR="${FAKE_CF_DIR}"
export XPRA_BIN="${FAKE_BIN}/xpra"
export TEST_TUNNEL_LOG="${LOG_DIR}/tunnel.log"
export TEST_REMOTE_TUNNEL_DIR="${REMOTE_TUNNEL_DIR}"

# Pre-populate unrelated SSH config entry to verify preservation
cat > "${FAKE_HOME}/.ssh/config" <<'EOF'
Host unrelated-host
    HostName 10.0.0.1
    User admin
EOF
chmod 0600 "${FAKE_HOME}/.ssh/config"

# ------------------------------------------------------------------------------
# Test 1: Tunnel subcommands run in order plan, create, route, config;
#         and --access-aud / --access-team reach tunnel.sh config
# ------------------------------------------------------------------------------
: > "${TEST_TUNNEL_LOG}"
"${SCRIPTS_DIR}/setup_mac.sh" \
  --provider modal \
  --admin-alias modal-head \
  --zone example.com \
  --access-aud "test-aud-tag" \
  --access-team "test-team" \
  --yes >/dev/null 2>&1

order_actual="$(awk '{print $1}' "${TEST_TUNNEL_LOG}" | tr '\n' ' ' | sed 's/ $//')"
assert_eq "plan create route config" "${order_actual}" "Tunnel subcommands run in order: plan, create, route, config"

config_line="$(grep '^config ' "${TEST_TUNNEL_LOG}" || true)"
if [[ "${config_line}" == *"--access-aud test-aud-tag"* && "${config_line}" == *"--access-team test-team"* ]]; then
  pass "--access-aud and --access-team reach tunnel.sh config"
else
  fail "--access-aud and --access-team missing from tunnel.sh config call: ${config_line}"
fi

# Verify create never runs without plan when invoked directly in stub
if sh "${FAKE_CF_DIR}/scripts/tunnel.sh" create "skill-no-plan" >/dev/null 2>&1; then
  fail "create succeeded without plan"
else
  pass "create never runs without plan"
fi

# ------------------------------------------------------------------------------
# Test 2: Generated remote config.yml contains no /Users/ path
# ------------------------------------------------------------------------------
"${SCRIPTS_DIR}/provision_host.sh" \
  --provider modal \
  --admin-alias modal-head \
  --zone example.com \
  --yes >/dev/null 2>&1

if [[ -f "${REMOTE_TUNNEL_DIR}/config.yml" ]]; then
  if grep -q '/Users/' "${REMOTE_TUNNEL_DIR}/config.yml"; then
    fail "Generated remote config.yml still contains /Users/ path"
  else
    pass "Generated remote config.yml contains no /Users/ path"
  fi
else
  fail "Remote config.yml was not transferred to runtime"
fi

# ------------------------------------------------------------------------------
# Test 3: SSH block is idempotent when written twice, and teardown removes
#         exactly that block
# ------------------------------------------------------------------------------
"${SCRIPTS_DIR}/setup_mac.sh" \
  --provider modal \
  --admin-alias modal-head \
  --zone example.com \
  --yes >/dev/null 2>&1

begin_count="$(grep -c '^# BEGIN get-remote-ui: modal-xpra$' "${FAKE_HOME}/.ssh/config" || true)"
assert_eq "1" "${begin_count}" "SSH block is idempotent when setup_mac.sh runs twice"

"${SCRIPTS_DIR}/teardown.sh" \
  --provider modal \
  --admin-alias modal-head \
  --zone example.com \
  --yes >/dev/null 2>&1

if grep -q 'get-remote-ui: modal-xpra' "${FAKE_HOME}/.ssh/config"; then
  fail "teardown.sh did not remove managed SSH block"
elif ! grep -q 'Host unrelated-host' "${FAKE_HOME}/.ssh/config"; then
  fail "teardown.sh removed unrelated SSH config entries"
else
  pass "teardown.sh removes exactly the managed SSH block"
fi

# ------------------------------------------------------------------------------
# Test 4: attach.sh exits non-zero when Access check fails
# ------------------------------------------------------------------------------
# Re-run setup_mac.sh so state exists for attach.sh
"${SCRIPTS_DIR}/setup_mac.sh" \
  --provider modal \
  --admin-alias modal-head \
  --zone example.com \
  --yes >/dev/null 2>&1

if TEST_ACCESS_FAIL=1 "${SCRIPTS_DIR}/attach.sh" --provider modal --yes >/dev/null 2>&1; then
  fail "attach.sh exited 0 when Access check failed"
else
  pass "attach.sh exits non-zero when Access check fails"
fi

# ------------------------------------------------------------------------------
# Test 5: No script calls pkill or killall, and remote payload never mentions cert.pem
# ------------------------------------------------------------------------------
if grep -rnE '(^|[[:space:];|&])(pkill|killall)\b' "${SCRIPTS_DIR}" --exclude-dir=tests | grep -v ':[[:space:]]*#' >/dev/null 2>&1; then
  fail "Found pkill or killall call in scripts"
else
  pass "No script calls pkill or killall"
fi

if grep -rn 'cert\.pem' "${SCRIPTS_DIR}/lib" >/dev/null 2>&1; then
  fail "Remote payload mentions cert.pem"
else
  pass "Remote payload never mentions cert.pem"
fi

# ------------------------------------------------------------------------------
# Test 6: Python guard derives python3.11 from a cpython-311 module name
# ------------------------------------------------------------------------------
derived_py="$(bash -c '
  eval "$(sed -n "/^derive_xpra_python_from_so()/,/^}/p" "'"${SCRIPTS_DIR}/lib/remote_provision.sh"'")"
  derive_xpra_python_from_so "/usr/lib/python3/dist-packages/xpra/util/rectangle.cpython-311-x86_64-linux-gnu.so"
')"
assert_eq "/usr/bin/python3.11" "${derived_py}" "Python guard derives /usr/bin/python3.11 from cpython-311 module"

printf '\nSummary: %d passed, %d failed\n' "${PASS_COUNT}" "${FAIL_COUNT}"
if [[ "${FAIL_COUNT}" -ne 0 ]]; then
  exit 1
fi
