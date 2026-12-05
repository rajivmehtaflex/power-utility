#!/bin/sh
# verify.sh - End-to-end HTTP and TCP verification for cloudflare-tunnel.
#
# Dependencies: POSIX sh, curl, nc, cloudflared (for tcp)
# Optional: python3 (for free local port selection)
#
# Usage:
#   sh verify.sh http <fqdn> [--expect access] [--timeout 90]
#   sh verify.sh tcp <fqdn> <port> [--timeout 30]
#
# Exit codes:
#   0  verification passed
#   1  verification failed (e.g. unexpected Cloudflare Access 302 without --expect access, or usage error)
#   2  timeout reached before service became healthy

set -eu

POLL_INTERVAL="${VERIFY_POLL_INTERVAL:-5}"

usage() {
  echo "Usage:" >&2
  echo "  $0 http <fqdn> [--expect access] [--timeout 90]" >&2
  echo "  $0 tcp <fqdn> <port> [--timeout 30]" >&2
  exit 1
}

cmd_http() {
  [ $# -ge 1 ] || usage
  fqdn="$1"
  shift

  expect_mode=""
  timeout=90

  while [ $# -gt 0 ]; do
    case "$1" in
      --expect)
        [ $# -ge 2 ] || usage
        expect_mode="$2"
        shift 2
        ;;
      --timeout)
        [ $# -ge 2 ] || usage
        timeout="$2"
        shift 2
        ;;
      *)
        echo "Error: unknown option: $1" >&2
        usage
        ;;
    esac
  done

  body_file=$(mktemp "${TMPDIR:-/tmp}/verify-body.XXXXXX")
  hdr_file=$(mktemp "${TMPDIR:-/tmp}/verify-hdr.XXXXXX")
  cleanup_http() {
    rm -f "$body_file" "$hdr_file"
  }
  trap cleanup_http EXIT INT TERM

  elapsed=0
  last_reason="no response"

  while [ "$elapsed" -le "$timeout" ]; do
    : >"$body_file"
    : >"$hdr_file"
    meta=$(curl -sS -D "$hdr_file" -o "$body_file" -w '%{http_code}\t%{redirect_url}' --max-time 10 "https://${fqdn}/" 2>/dev/null || echo "000	")
    code=$(printf '%s' "$meta" | cut -f1)
    redir=$(printf '%s' "$meta" | cut -f2)

    if [ -z "$redir" ]; then
      redir=$(awk 'tolower($1)=="location:" {print $2; exit}' "$hdr_file" 2>/dev/null | tr -d '\r' || true)
    fi

    body_size=$(wc -c <"$body_file" | tr -d ' ')

    # 302 to *.cloudflareaccess.com
    case "$code:$redir" in
      302:*cloudflareaccess.com*)
        if [ "$expect_mode" = "access" ]; then
          echo "PASS: $fqdn returned 302 to Cloudflare Access ($redir)"
          return 0
        else
          echo "FAIL: $fqdn redirected to Cloudflare Access ($redir) without --expect access" >&2
          return 1
        fi
        ;;
    esac

    # 5xx with 1033 -> transient tunnel error
    if [ "$code" -ge 500 ] 2>/dev/null && grep -q '1033' "$body_file" 2>/dev/null; then
      last_reason="HTTP $code (Cloudflare 1033)"
    elif [ "$code" = "502" ]; then
      last_reason="HTTP 502 Bad Gateway"
    elif [ "$code" = "404" ] && [ "$body_size" -eq 0 ]; then
      last_reason="HTTP 404 with empty body"
    elif [ "$code" -ge 200 ] 2>/dev/null && [ "$code" -le 499 ] 2>/dev/null && [ "$body_size" -gt 0 ]; then
      echo "PASS: $fqdn returned HTTP $code (${body_size} bytes)"
      return 0
    elif [ "$code" = "000" ]; then
      last_reason="connection/TLS/DNS failure"
    else
      last_reason="HTTP $code (${body_size} bytes)"
    fi

    if [ "$elapsed" -ge "$timeout" ]; then
      break
    fi
    sleep "$POLL_INTERVAL"
    step="$POLL_INTERVAL"
    [ "$step" -ge 1 ] 2>/dev/null || step=1
    elapsed=$((elapsed + step))
  done

  echo "TIMEOUT: $fqdn did not become ready within ${timeout}s (last: $last_reason)" >&2
  return 2
}

pick_free_port() {
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()'
  else
    echo "20299"
  fi
}

cmd_tcp() {
  [ $# -ge 1 ] || usage
  fqdn="$1"
  shift
  if [ $# -ge 1 ]; then
    case "$1" in
      --*) ;;
      *) shift ;;
    esac
  fi

  timeout=30
  while [ $# -gt 0 ]; do
    case "$1" in
      --timeout)
        [ $# -ge 2 ] || usage
        timeout="$2"
        shift 2
        ;;
      *)
        echo "Error: unknown option: $1" >&2
        usage
        ;;
    esac
  done

  local_port=$(pick_free_port)
  access_pid=""
  cleanup_tcp() {
    if [ -n "$access_pid" ] && kill -0 "$access_pid" 2>/dev/null; then
      kill "$access_pid" 2>/dev/null || true
      wait "$access_pid" 2>/dev/null || true
    fi
  }
  trap cleanup_tcp EXIT INT TERM

  cloudflared access tcp --hostname "$fqdn" --url "127.0.0.1:${local_port}" >/dev/null 2>&1 &
  access_pid=$!

  elapsed=0
  while [ "$elapsed" -le "$timeout" ]; do
    if ! kill -0 "$access_pid" 2>/dev/null; then
      echo "FAIL: cloudflared access tcp exited prematurely for $fqdn" >&2
      return 1
    fi
    if nc -z 127.0.0.1 "$local_port" >/dev/null 2>&1; then
      echo "PASS: TCP tunnel $fqdn reachable via 127.0.0.1:${local_port}"
      return 0
    fi
    if [ "$elapsed" -ge "$timeout" ]; then
      break
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done

  echo "TIMEOUT: TCP tunnel $fqdn did not accept connections within ${timeout}s" >&2
  return 2
}

[ $# -ge 1 ] || usage
sub="$1"
shift

case "$sub" in
  http) cmd_http "$@" ;;
  tcp) cmd_tcp "$@" ;;
  -h|--help) usage ;;
  *) usage ;;
esac
