#!/bin/sh
# run.sh - Offline test suite (O1-O6) for cloudflare-tunnel scripts.
#
# Dependencies: POSIX sh, jq or python3, chmod, mktemp
# Usage:
#   sh scripts/tests/run.sh

set -eu

TESTS_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
SCRIPTS_DIR=$(CDPATH='' cd -- "$TESTS_DIR/.." && pwd)

PASS_COUNT=0
FAIL_COUNT=0

TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/cf-tunnel-test.XXXXXX")
cleanup() {
  rm -rf "$TMP_ROOT"
}
trap cleanup EXIT INT TERM

FAKE_HOME="$TMP_ROOT/home"
STUB_BIN="$TMP_ROOT/bin"
STATE_DIR="$TMP_ROOT/state"
mkdir -p "$FAKE_HOME/.cloudflared" "$STUB_BIN" "$STATE_DIR"

# Sentinel secrets that must NEVER appear in any output
SECRET_CERT="SUPER_SECRET_CERT_PEM_VALUE_9911"
SECRET_API_TOKEN="SUPER_SECRET_CF_API_TOKEN_8822"
SECRET_TUNNEL_TOKEN="SUPER_SECRET_TUNNEL_TOKEN_7733"
SECRET_CRED="SUPER_SECRET_CREDENTIAL_4455"

printf '%s\n' "$SECRET_CERT" >"$FAKE_HOME/.cloudflared/cert.pem"
chmod 600 "$FAKE_HOME/.cloudflared/cert.pem"

# Create stubbed binaries
cat <<'EOF' >"$STUB_BIN/cloudflared"
#!/bin/sh
set -eu
STATE_DIR="${TEST_STATE_DIR:?}"
case "${1:-}" in
  --version)
    echo "cloudflared version 2026.12.0-stub"
    exit 0
    ;;
  tunnel)
    shift
    # Skip tunnel-level flags like --config, --metrics
    cfg=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --config) cfg="$2"; shift 2 ;;
        --metrics) shift 2 ;;
        *) break ;;
      esac
    done
    sub="${1:-}"
    shift || true
    case "$sub" in
      list)
        if [ -f "$STATE_DIR/tunnel_list_json" ]; then
          cat "$STATE_DIR/tunnel_list_json"
        else
          echo "null"
        fi
        ;;
      create)
        cred_file=""
        tname=""
        while [ $# -gt 0 ]; do
          case "$1" in
            --credentials-file) cred_file="$2"; shift 2 ;;
            *) tname="$1"; shift ;;
          esac
        done
        tid="11111111-2222-3333-4444-555555555555"
        printf '{"AccountTag":"acc","TunnelSecret":"%s","TunnelID":"%s"}\n' "${TEST_SECRET_CRED:-secret}" "$tid" >"$cred_file"
        echo "$tname" >>"$STATE_DIR/created_tunnels"
        echo "Created tunnel $tname with id $tid"
        ;;
      route)
        # route dns <name> <fqdn>
        echo "$*" >>"$STATE_DIR/routed_calls"
        ;;
      ingress)
        # ingress validate
        [ -n "$cfg" ] && [ -f "$cfg" ] || exit 1
        ;;
      ready)
        exit 0
        ;;
      cleanup|delete)
        echo "$sub $*" >>"$STATE_DIR/deleted_tunnels"
        ;;
      *)
        exit 0
        ;;
    esac
    ;;
  access)
    # cloudflared access tcp ...
    sleep 5 &
    wait
    ;;
  *)
    exit 0
    ;;
esac
EOF

cat <<'EOF' >"$STUB_BIN/cf"
#!/bin/sh
set -eu
STATE_DIR="${TEST_STATE_DIR:?}"
echo "result_info: {\"page\":1,\"per_page\":100,\"count\":0}" >&2
case "${1:-}:${2:-}:${3:-}" in
  dns:records:list)
    if [ -f "$STATE_DIR/cf_records_list" ]; then
      cat "$STATE_DIR/cf_records_list"
    else
      echo "[]"
    fi
    ;;
  dns:records:get)
    if [ -f "$STATE_DIR/cf_record_get" ]; then
      cat "$STATE_DIR/cf_record_get"
    else
      echo "{}"
    fi
    ;;
  dns:records:delete)
    echo "$*" >>"$STATE_DIR/cf_deleted_records"
    echo '{"success":true}'
    ;;
  *)
    echo "{}"
    ;;
esac
EOF

cat <<'EOF' >"$STUB_BIN/curl"
#!/bin/sh
set -eu
STATE_DIR="${TEST_STATE_DIR:?}"
out_file=""
hdr_file=""
write_fmt=""
url=""
method="GET"
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out_file="$2"; shift 2 ;;
    -D) hdr_file="$2"; shift 2 ;;
    -w) write_fmt="$2"; shift 2 ;;
    -X) method="$2"; shift 2 ;;
    -H|--max-time) shift 2 ;;
    -sS|-fsS|-s|-f) shift ;;
    -*) shift ;;
    *) url="$1"; shift ;;
  esac
done

# REST API calls
case "$url" in
  *api.cloudflare.com*/zones?name=*)
    printf '{"success":true,"result":[{"id":"0123456789abcdef0123456789abcdef"}]}'
    exit 0
    ;;
  *api.cloudflare.com*/workers/routes*)
    printf '{"success":true,"result":[{"id":"r1","pattern":"app.example.com/*"}]}'
    exit 0
    ;;
  *api.cloudflare.com*/dns_records*)
    printf '{"success":true,"result":[]}'
    exit 0
    ;;
esac

# verify.sh HTTP calls
code=$(cat "$STATE_DIR/http_code" 2>/dev/null || echo "200")
body=$(cat "$STATE_DIR/http_body" 2>/dev/null || echo "hello world")
redir=$(cat "$STATE_DIR/http_redir" 2>/dev/null || echo "")

if [ -n "$out_file" ]; then
  printf '%s' "$body" >"$out_file"
fi
if [ -n "$hdr_file" ] && [ -n "$redir" ]; then
  printf 'Location: %s\r\n' "$redir" >"$hdr_file"
fi
if [ -n "$write_fmt" ]; then
  printf '%s\t%s' "$code" "$redir"
fi
EOF

cat <<'EOF' >"$STUB_BIN/dig"
#!/bin/sh
echo "11111111-2222-3333-4444-555555555555.cfargotunnel.com."
EOF

cat <<'EOF' >"$STUB_BIN/nc"
#!/bin/sh
exit 0
EOF

chmod +x "$STUB_BIN/cloudflared" "$STUB_BIN/cf" "$STUB_BIN/curl" "$STUB_BIN/dig" "$STUB_BIN/nc"

BASE_PATH="$STUB_BIN:/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"

pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
  echo "PASS: $1"
}

fail() {
  FAIL_COUNT=$((FAIL_COUNT + 1))
  echo "FAIL: $1" >&2
}

assert_no_secrets() {
  text="$1"
  label="$2"
  for s in "$SECRET_CERT" "$SECRET_API_TOKEN" "$SECRET_TUNNEL_TOKEN" "$SECRET_CRED"; do
    if printf '%s' "$text" | grep -qF "$s"; then
      fail "$label (leaked secret!)"
      return 1
    fi
  done
  return 0
}

echo "=== O1: preflight.sh ==="
export HOME="$FAKE_HOME"
export PATH="$BASE_PATH"
export TEST_STATE_DIR="$STATE_DIR"
export TEST_SECRET_CRED="$SECRET_CRED"
export CLOUDFLARE_API_TOKEN="$SECRET_API_TOKEN"
export TUNNEL_TOKEN="$SECRET_TUNNEL_TOKEN"
export VERIFY_POLL_INTERVAL=1

echo "null" >"$STATE_DIR/tunnel_list_json"
out=$(sh "$SCRIPTS_DIR/preflight.sh" 2>&1) || { echo "$out"; fail "O1a preflight null tunnel list"; }
printf '%s' "$out" | grep -q "live_auth: ok (tunnels: 0)" || fail "O1a expected tunnels: 0"
printf '%s' "$out" | grep -q "^READY$" || fail "O1a expected READY"
printf '%s' "$out" | grep -q "protected, will not be modified" || fail "O1a expected config.yml protection notice"
printf '%s' "$out" | grep -q "env_overrides: TUNNEL_TOKEN" || fail "O1a expected TUNNEL_TOKEN in env_overrides"
assert_no_secrets "$out" "O1a secret scan"
pass "O1a preflight null tunnel list + READY + no secrets"

# O1b: --connector skips cert/auth/DNS checks
out_conn=$(HOME="$TMP_ROOT/empty_home" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/preflight.sh" --connector 2>&1) || { echo "$out_conn"; fail "O1b --connector"; }
printf '%s' "$out_conn" | grep -q "^READY$" || fail "O1b --connector expected READY"
pass "O1b preflight --connector"

# O1c: exit 10 missing cloudflared, 11 not auth, 12 unsupported OS, 13 missing cf+token
NO_CF_BIN="$TMP_ROOT/no_cf_bin"
mkdir -p "$NO_CF_BIN"
ln -sf /bin/sh "$NO_CF_BIN/sh"
ln -sf /usr/bin/uname "$NO_CF_BIN/uname"
ln -sf /usr/bin/awk "$NO_CF_BIN/awk"
ln -sf /usr/bin/tr "$NO_CF_BIN/tr"
ln -sf /usr/bin/wc "$NO_CF_BIN/wc"
ln -sf /usr/bin/find "$NO_CF_BIN/find"
ln -sf /usr/bin/sed "$NO_CF_BIN/sed"
ln -sf /usr/bin/head "$NO_CF_BIN/head"
set +e
PATH="$NO_CF_BIN" sh "$SCRIPTS_DIR/preflight.sh" >/dev/null 2>&1
rc10=$?
set -e
[ "$rc10" -eq 10 ] || fail "O1c expected exit 10, got $rc10"

set +e
HOME="$TMP_ROOT/no_cert_home" sh "$SCRIPTS_DIR/preflight.sh" >/dev/null 2>&1
rc11=$?
set -e
[ "$rc11" -eq 11 ] || fail "O1c expected exit 11, got $rc11"

BAD_OS_BIN="$TMP_ROOT/bad_os_bin"
mkdir -p "$BAD_OS_BIN"
printf '#!/bin/sh\necho Plan9\n' >"$BAD_OS_BIN/uname"
chmod +x "$BAD_OS_BIN/uname"
set +e
PATH="$BAD_OS_BIN:$BASE_PATH" sh "$SCRIPTS_DIR/preflight.sh" >/dev/null 2>&1
rc12=$?
set -e
[ "$rc12" -eq 12 ] || fail "O1c expected exit 12, got $rc12"

NO_DNS_BIN="$TMP_ROOT/no_dns_bin"
mkdir -p "$NO_DNS_BIN"
cp "$STUB_BIN/cloudflared" "$NO_DNS_BIN/cloudflared"
cp "$STUB_BIN/dig" "$NO_DNS_BIN/dig"
cp "$STUB_BIN/curl" "$NO_DNS_BIN/curl"
chmod +x "$NO_DNS_BIN/cloudflared" "$NO_DNS_BIN/dig" "$NO_DNS_BIN/curl"
out_nodns=$(cd "$TMP_ROOT" && PATH="$NO_DNS_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/preflight.sh" 2>&1) || { echo "$out_nodns"; fail "O1c tokenless preflight should be READY"; }
printf '%s' "$out_nodns" | grep -q "dns_backend: dig-or-doh" || fail "O1c expected dns_backend: dig-or-doh"
printf '%s' "$out_nodns" | grep -q "^READY$" || fail "O1c expected READY without cf/token"
pass "O1c preflight exit codes 10, 11, 12 + tokenless READY"

echo "=== O2: dns.sh ==="
echo '[{"id":"rec1","type":"CNAME","name":"app.example.com","content":"11111111-2222-3333-4444-555555555555.cfargotunnel.com"}]' >"$STATE_DIR/cf_records_list"
dns_out=$(sh "$SCRIPTS_DIR/dns.sh" lookup app.example.com example.com) || fail "O2a dns lookup"
printf '%s' "$dns_out" | grep -q '"rec1"' || fail "O2a expected rec1 in stdout"
if printf '%s' "$dns_out" | grep -q 'result_info:'; then
  fail "O2a stderr result_info: leaked into stdout"
fi
pass "O2a dns lookup ignores stderr result_info:"

# O2b: ownership-checked delete refuses non-matching record with exit 3
echo '{"id":"rec_other","type":"A","name":"app.example.com","content":"1.2.3.4"}' >"$STATE_DIR/cf_record_get"
set +e
sh "$SCRIPTS_DIR/dns.sh" delete rec_other 11111111-2222-3333-4444-555555555555 example.com >/dev/null 2>&1
rc3=$?
set -e
[ "$rc3" -eq 3 ] || fail "O2b expected exit 3 for non-matching record, got $rc3"

# O2c: ownership-checked delete succeeds for matching CNAME
echo '{"id":"rec1","type":"CNAME","name":"app.example.com","content":"11111111-2222-3333-4444-555555555555.cfargotunnel.com"}' >"$STATE_DIR/cf_record_get"
sh "$SCRIPTS_DIR/dns.sh" delete rec1 11111111-2222-3333-4444-555555555555 example.com >/dev/null || fail "O2c matching delete failed"
pass "O2b/c dns ownership-checked delete"

# O2d: routes
routes_out=$(sh "$SCRIPTS_DIR/dns.sh" routes example.com app.example.com) || fail "O2d routes"
printf '%s' "$routes_out" | grep -q 'app.example.com' || fail "O2d expected route"
routes_notoken=$(CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" routes example.com app.example.com 2>/dev/null) || fail "O2d routes without token"
[ "$routes_notoken" = "[]" ] || fail "O2d routes without token expected [], got $routes_notoken"
pass "O2d dns routes (with and without token)"

# O2e: tokenless dig/DoH lookup and exit 4 delete
dig_lookup=$(PATH="$NO_DNS_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" lookup app.example.com example.com) || fail "O2e dig lookup"
printf '%s' "$dig_lookup" | grep -q 'cfargotunnel.com' || fail "O2e expected dig record"

EMPTY_DIG_BIN="$TMP_ROOT/empty_dig_bin"
mkdir -p "$EMPTY_DIG_BIN"
cp "$STUB_BIN/cloudflared" "$EMPTY_DIG_BIN/cloudflared"
printf '#!/bin/sh\nexit 0\n' >"$EMPTY_DIG_BIN/dig"
chmod +x "$EMPTY_DIG_BIN/dig" "$EMPTY_DIG_BIN/cloudflared"
empty_dig_lookup=$(PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" lookup free.example.com example.com) || fail "O2e empty dig lookup"
[ "$empty_dig_lookup" = "[]" ] || fail "O2e expected [] from empty dig, got $empty_dig_lookup"

set +e
err4=$(PATH="$NO_DNS_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" delete rec1 11111111-2222-3333-4444-555555555555 example.com 2>&1)
rc4=$?
set -e
[ "$rc4" -eq 4 ] || fail "O2e expected exit 4 without cf/token, got $rc4"
printf '%s' "$err4" | grep -qi "Dashboard" || fail "O2e expected Dashboard reminder on exit 4"
pass "O2e tokenless dig lookup + exit 4 delete reminder"

echo "=== O3 & O4: tunnel.sh guards + secret scan ==="
STATIC_BAD="$TMP_ROOT/static_bad"
mkdir -p "$STATIC_BAD"
printf 'SECRET=123\n' >"$STATIC_BAD/.env"
echo '[]' >"$STATE_DIR/cf_records_list"

set +e
sh "$SCRIPTS_DIR/tunnel.sh" plan demo example.com --static-dir "$STATIC_BAD" >/dev/null 2>&1
rc_env=$?
set -e
[ "$rc_env" -eq 2 ] || fail "O4a expected exit 2 for .env in static dir, got $rc_env"
[ ! -d "$FAKE_HOME/.cloudflared/skill/skill-demo" ] || fail "O4a dir should not be created on .env refusal"
pass "O4a .env static-folder guard"

set +e
sh "$SCRIPTS_DIR/tunnel.sh" plan a.b example.com >/dev/null 2>&1
rc_dot=$?
set -e
[ "$rc_dot" -eq 2 ] || fail "O4b expected exit 2 for multi-level label, got $rc_dot"
pass "O4b multi-level/apex label guard"

echo '[{"id":"rec_exist","type":"A","content":"1.2.3.4"}]' >"$STATE_DIR/cf_records_list"
set +e
sh "$SCRIPTS_DIR/tunnel.sh" plan existing example.com >/dev/null 2>&1
rc_exist=$?
set -e
[ "$rc_exist" -eq 3 ] || fail "O4c expected exit 3 for existing DNS record, got $rc_exist"
pass "O4c existing DNS record guard"

echo "=== O5: partial-failure teardown + gc ==="
echo '[]' >"$STATE_DIR/cf_records_list"
STATIC_OK="$TMP_ROOT/static_ok"
mkdir -p "$STATIC_OK"
printf '<h1>ok</h1>\n' >"$STATIC_OK/index.html"

all_out=""
o=$(sh "$SCRIPTS_DIR/tunnel.sh" plan demo example.com --static-dir "$STATIC_OK" 2>&1) || fail "O5 plan"
all_out="$all_out$o"
o=$(sh "$SCRIPTS_DIR/tunnel.sh" create skill-demo 2>&1) || fail "O5 create"
all_out="$all_out$o"
o=$(sh "$SCRIPTS_DIR/tunnel.sh" route skill-demo 2>&1) || fail "O5 route"
all_out="$all_out$o"
# Simulate partial failure before config/start: teardown must undo routed + created
echo '[{"id":"rec1","type":"CNAME","name":"demo.example.com","content":"11111111-2222-3333-4444-555555555555.cfargotunnel.com"}]' >"$STATE_DIR/cf_records_list"
o=$(sh "$SCRIPTS_DIR/tunnel.sh" teardown skill-demo --yes 2>&1) || fail "O5 teardown"
all_out="$all_out$o"
[ ! -d "$FAKE_HOME/.cloudflared/skill/skill-demo" ] || fail "O5 teardown did not remove skill-demo dir"
assert_no_secrets "$all_out" "O3 secret scan on tunnel lifecycle"
pass "O5 partial-failure teardown + O3 secret scan"

# O5b: tokenless/cf-less plan -> create -> route -> teardown
if command -v jq >/dev/null 2>&1; then
  ln -sf "$(command -v jq)" "$EMPTY_DIG_BIN/jq"
elif command -v python3 >/dev/null 2>&1; then
  ln -sf "$(command -v python3)" "$EMPTY_DIG_BIN/python3"
fi
tl_out=$(cd "$TMP_ROOT" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/tunnel.sh" plan colab example.com 2>&1) || fail "O5b tokenless plan"
(cd "$TMP_ROOT" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/tunnel.sh" create skill-colab >/dev/null 2>&1) || fail "O5b tokenless create"
(cd "$TMP_ROOT" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/tunnel.sh" route skill-colab >/dev/null 2>&1) || fail "O5b tokenless route"
td_out=$(cd "$TMP_ROOT" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/tunnel.sh" teardown skill-colab --yes 2>&1) || fail "O5b tokenless teardown"
[ ! -d "$FAKE_HOME/.cloudflared/skill/skill-colab" ] || fail "O5b tokenless teardown did not remove dir"
printf '%s' "$td_out" | grep -q "gc --zone" || fail "O5b expected gc --zone cleanup instructions"
pass "O5b tokenless/cf-less lifecycle + graceful teardown"

# gc with null tunnel list and non-skill tunnel protection
echo "null" >"$STATE_DIR/tunnel_list_json"
sh "$SCRIPTS_DIR/tunnel.sh" gc >/dev/null || fail "O5 gc null"
echo '[{"name":"prod-main","id":"999"},{"name":"skill-orphan","id":"888"}]' >"$STATE_DIR/tunnel_list_json"
: >"$STATE_DIR/deleted_tunnels"
sh "$SCRIPTS_DIR/tunnel.sh" gc --delete --yes >/dev/null || fail "O5 gc --delete"
if grep -q "prod-main" "$STATE_DIR/deleted_tunnels"; then
  fail "O5 gc touched non-skill tunnel prod-main!"
fi
grep -q "skill-orphan" "$STATE_DIR/deleted_tunnels" || fail "O5 gc did not delete skill-orphan"
pass "O5 gc only deletes skill-prefixed tunnels"

echo "=== O6: verify.sh HTTP + TCP ==="
echo "200" >"$STATE_DIR/http_code"
echo "<html>ok</html>" >"$STATE_DIR/http_body"
echo "" >"$STATE_DIR/http_redir"
sh "$SCRIPTS_DIR/verify.sh" http demo.example.com --timeout 2 >/dev/null || fail "O6a http 200"
pass "O6a verify http 200"

echo "302" >"$STATE_DIR/http_code"
echo "" >"$STATE_DIR/http_body"
echo "https://myteam.cloudflareaccess.com/cdn-cgi/access/login" >"$STATE_DIR/http_redir"
set +e
sh "$SCRIPTS_DIR/verify.sh" http demo.example.com --timeout 2 >/dev/null 2>&1
rc_acc=$?
set -e
[ "$rc_acc" -eq 1 ] || fail "O6b expected exit 1 for unexpected Access 302, got $rc_acc"
sh "$SCRIPTS_DIR/verify.sh" http demo.example.com --expect access --timeout 2 >/dev/null || fail "O6b expected pass with --expect access"
pass "O6b verify http 302 Access check"

echo "502" >"$STATE_DIR/http_code"
echo "Bad Gateway" >"$STATE_DIR/http_body"
echo "" >"$STATE_DIR/http_redir"
set +e
sh "$SCRIPTS_DIR/verify.sh" http demo.example.com --timeout 1 >/dev/null 2>&1
rc_to=$?
set -e
[ "$rc_to" -eq 2 ] || fail "O6c expected exit 2 on 502 timeout, got $rc_to"
pass "O6c verify http 502 timeout"

sh "$SCRIPTS_DIR/verify.sh" tcp demo.example.com 22 --timeout 2 >/dev/null || fail "O6d verify tcp"
sh "$SCRIPTS_DIR/verify.sh" tcp demo.example.com --timeout 2 >/dev/null || fail "O6d verify tcp without port"
pass "O6d verify tcp (with and without port)"

echo "=== O7: multi-protocol config + --no-tls-verify ==="
echo '[]' >"$STATE_DIR/cf_records_list"
sh "$SCRIPTS_DIR/tunnel.sh" plan pg example.com --url "tcp://127.0.0.1:5432" >/dev/null || fail "O7 plan tcp"
sh "$SCRIPTS_DIR/tunnel.sh" create skill-pg >/dev/null 2>&1 || fail "O7 create tcp"
for svc in "tcp://127.0.0.1:5432" "ssh://127.0.0.1:22" "rdp://127.0.0.1:3389" "smb://127.0.0.1:445" "ws://127.0.0.1:8080" "wss://127.0.0.1:8443" "unix:/tmp/app.sock" "udp://127.0.0.1:5353"; do
  sh "$SCRIPTS_DIR/tunnel.sh" config skill-pg --url "$svc" >/dev/null || fail "O7 config $svc"
  grep -q "service: $svc" "$FAKE_HOME/.cloudflared/skill/skill-pg/config.yml" || fail "O7 config missing $svc"
done
sh "$SCRIPTS_DIR/tunnel.sh" config skill-pg --url "https://127.0.0.1:8443" --no-tls-verify >/dev/null || fail "O7 config --no-tls-verify"
grep -q "noTLSVerify: true" "$FAKE_HOME/.cloudflared/skill/skill-pg/config.yml" || fail "O7 missing noTLSVerify: true"
sh "$SCRIPTS_DIR/tunnel.sh" teardown skill-pg --yes >/dev/null 2>&1 || fail "O7 teardown"
pass "O7 multi-protocol ingress config + --no-tls-verify"

echo "=== O8: find_cf (./node_modules/.bin/cf), dns.sh orphans, gc --zone ==="
PROJ_DIR="$TMP_ROOT/proj"
mkdir -p "$PROJ_DIR/node_modules/.bin"
cp "$STUB_BIN/cf" "$PROJ_DIR/node_modules/.bin/cf"
chmod +x "$PROJ_DIR/node_modules/.bin/cf"
echo '[]' >"$STATE_DIR/cf_records_list"

out_local_cf=$(cd "$PROJ_DIR" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/preflight.sh" 2>&1) || fail "O8a preflight with local ./node_modules/.bin/cf"
printf '%s' "$out_local_cf" | grep -q "tool_cf: present (./node_modules/.bin/cf)" || fail "O8a expected ./node_modules/.bin/cf in preflight"
(cd "$PROJ_DIR" && PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" lookup free.example.com example.com >/dev/null) || fail "O8a dns lookup via ./node_modules/.bin/cf"
pass "O8a find_cf detects ./node_modules/.bin/cf"

# O8b: dns.sh orphans
echo '[{"id":"active-tid","name":"active-tun"}]' >"$STATE_DIR/tunnel_list_json"
cat <<'EOF' >"$STATE_DIR/cf_records_list"
[
  {"id":"rec-active","type":"CNAME","name":"live.example.com","content":"active-tid.cfargotunnel.com"},
  {"id":"rec-orphan","type":"CNAME","name":"colabapp.example.com","content":"dead-tid-999.cfargotunnel.com"},
  {"id":"rec-ext","type":"CNAME","name":"www.example.com","content":"cdn.other.net"}
]
EOF
orphans_out=$(sh "$SCRIPTS_DIR/dns.sh" orphans example.com) || fail "O8b dns.sh orphans"
printf '%s' "$orphans_out" | grep -q '"rec-orphan"' || fail "O8b expected rec-orphan"
if printf '%s' "$orphans_out" | grep -q 'rec-active\|rec-ext'; then
  fail "O8b included non-orphan record"
fi

set +e
PATH="$EMPTY_DIG_BIN:/usr/bin:/bin" CLOUDFLARE_API_TOKEN="" sh "$SCRIPTS_DIR/dns.sh" orphans example.com >/dev/null 2>&1
rc_orph4=$?
set -e
[ "$rc_orph4" -eq 4 ] || fail "O8b expected exit 4 without cf/token, got $rc_orph4"
pass "O8b dns.sh orphans + exit 4 without cf/token"

# O8c: tunnel.sh gc --zone ... --delete --yes
echo '[{"id":"rec-orphan","type":"CNAME","name":"colabapp.example.com","content":"dead-tid-999.cfargotunnel.com"}]' >"$STATE_DIR/cf_records_list"
echo '{"id":"rec-orphan","type":"CNAME","name":"colabapp.example.com","content":"dead-tid-999.cfargotunnel.com"}' >"$STATE_DIR/cf_record_get"
: >"$STATE_DIR/cf_deleted_records"
gc_dry=$(sh "$SCRIPTS_DIR/tunnel.sh" gc --zone example.com) || fail "O8c gc --zone dry-run"
printf '%s' "$gc_dry" | grep -q "gc orphan_cname: colabapp.example.com" || fail "O8c expected orphan_cname in dry-run"
sh "$SCRIPTS_DIR/tunnel.sh" gc --zone example.com --delete --yes >/dev/null || fail "O8c gc --zone --delete --yes"
grep -q "rec-orphan" "$STATE_DIR/cf_deleted_records" || fail "O8c expected rec-orphan to be deleted"
pass "O8c tunnel.sh gc --zone dry-run and --delete --yes"

echo "=== SUMMARY: $PASS_COUNT passed, $FAIL_COUNT failed ==="
[ "$FAIL_COUNT" -eq 0 ]
