#!/usr/bin/env bash
# run_tunnel.sh - Detached cloudflared connector supervisor for the remote runtime.
# Mirrors cloudflare-tunnel's cmd_supervise with http2 fallback on non-zero exit.

set -euo pipefail

CFG="/var/lib/get-remote-ui/tunnel/config.yml"
PIDFILE="/var/lib/get-remote-ui/tunnel/cloudflared.pid"
LOGFILE="/var/lib/get-remote-ui/tunnel/cloudflared.log"
STOPFILE="/var/lib/get-remote-ui/tunnel/stop"
METRICS="127.0.0.1:20241"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)
      CFG="$2"
      shift 2
      ;;
    --pidfile)
      PIDFILE="$2"
      shift 2
      ;;
    --logfile)
      LOGFILE="$2"
      shift 2
      ;;
    --stopfile)
      STOPFILE="$2"
      shift 2
      ;;
    --metrics)
      METRICS="$2"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [[ ! -f "${CFG}" ]]; then
  echo "Missing tunnel config: ${CFG}" >&2
  exit 1
fi

CLOUDFLARED_CMD="${CLOUDFLARED_CMD:-$(command -v cloudflared || true)}"
if [[ -z "${CLOUDFLARED_CMD}" ]]; then
  echo "cloudflared binary not found in PATH" >&2
  exit 1
fi

proto_flag=""
while [[ ! -e "${STOPFILE}" ]]; do
  set +e
  if [[ -n "${proto_flag}" ]]; then
    "${CLOUDFLARED_CMD}" tunnel --config "${CFG}" --no-autoupdate \
      --pidfile "${PIDFILE}" --logfile "${LOGFILE}" --metrics "${METRICS}" \
      --protocol "${proto_flag}" run
  else
    "${CLOUDFLARED_CMD}" tunnel --config "${CFG}" --no-autoupdate \
      --pidfile "${PIDFILE}" --logfile "${LOGFILE}" --metrics "${METRICS}" \
      run
  fi
  rc=$?
  set -e

  if [[ -e "${STOPFILE}" ]]; then
    break
  fi
  if [[ "${rc}" -ne 0 ]]; then
    proto_flag="http2"
  fi
  sleep 2
done
