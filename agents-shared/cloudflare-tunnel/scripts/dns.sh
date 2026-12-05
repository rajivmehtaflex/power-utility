#!/bin/sh
# dns.sh - DNS record lookup, ownership-checked delete, and Workers routes check.
#
# Dependencies: POSIX sh, jq (or python3), curl (for REST fallback / routes)
# Optional: cf CLI, CLOUDFLARE_API_TOKEN
#
# Usage:
#   sh dns.sh lookup <fqdn> <zone>
#   sh dns.sh delete <record-id> <tunnel-id> <zone>
#   sh dns.sh routes <zone> <fqdn>
#   sh dns.sh orphans <zone>
#
# Exit codes:
#   0  success
#   1  usage / general error / API failure
#   3  delete refused (record not found or not a CNAME to <tunnel-id>.cfargotunnel.com)
#   4  DNS write/list unavailable (neither cf CLI nor CLOUDFLARE_API_TOKEN is set)

set -eu

CF_API_BASE="${CLOUDFLARE_API_BASE:-https://api.cloudflare.com/client/v4}"

usage() {
  echo "Usage:" >&2
  echo "  $0 lookup <fqdn> <zone>" >&2
  echo "  $0 delete <record-id> <tunnel-id> <zone>" >&2
  echo "  $0 routes <zone> <fqdn>" >&2
  echo "  $0 orphans <zone>" >&2
  exit 1
}

find_cf() {
  if command -v cf >/dev/null 2>&1; then
    command -v cf
  elif [ -x "./node_modules/.bin/cf" ]; then
    printf '%s\n' "./node_modules/.bin/cf"
  else
    return 1
  fi
}

require_json_tool() {
  if command -v jq >/dev/null 2>&1; then
    echo "jq"
  elif command -v python3 >/dev/null 2>&1; then
    echo "python3"
  else
    echo "Error: jq or python3 is required for JSON parsing" >&2
    exit 1
  fi
}

rest_get() {
  path="$1"
  if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
    echo "Error: CLOUDFLARE_API_TOKEN is not set" >&2
    return 1
  fi
  curl -fsS -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
    -H "Content-Type: application/json" \
    "${CF_API_BASE}${path}"
}

rest_delete() {
  path="$1"
  if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
    echo "Error: CLOUDFLARE_API_TOKEN is not set" >&2
    return 1
  fi
  curl -fsS -X DELETE -H "Authorization: Bearer $CLOUDFLARE_API_TOKEN" \
    -H "Content-Type: application/json" \
    "${CF_API_BASE}${path}"
}

resolve_zone_id() {
  zone="$1"
  case "$zone" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      printf '%s\n' "$zone"
      return 0
      ;;
  esac
  resp=$(rest_get "/zones?name=${zone}") || return 1
  jtool=$(require_json_tool)
  if [ "$jtool" = "jq" ]; then
    zid=$(printf '%s' "$resp" | jq -r '.result[0].id // empty')
  else
    zid=$(printf '%s' "$resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); r=d.get("result") or []; print(r[0]["id"] if r else "")')
  fi
  if [ -z "$zid" ]; then
    echo "Error: could not resolve zone ID for $zone" >&2
    return 1
  fi
  printf '%s\n' "$zid"
}

normalize_records_array() {
  raw="$1"
  jtool=$(require_json_tool)
  if [ "$jtool" = "jq" ]; then
    printf '%s' "$raw" | jq -c 'if type == "array" then . elif (.result? | type == "array") then .result elif . == null then [] else [.] end'
  else
    printf '%s' "$raw" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(json.dumps(d if isinstance(d,list) else (d["result"] if isinstance(d,dict) and isinstance(d.get("result"),list) else ([] if d is None else [d]))))'
  fi
}

cmd_lookup() {
  [ $# -eq 2 ] || usage
  fqdn="$1"
  zone="$2"

  if CF_BIN=$(find_cf 2>/dev/null); then
    if out=$("$CF_BIN" dns records list -q --zone "$zone" --name "$fqdn" --per-page 100 2>/dev/null); then
      if [ -n "$out" ]; then
        normalize_records_array "$out"
        return 0
      fi
    fi
  fi

  if [ -n "${CLOUDFLARE_API_TOKEN:-}" ]; then
    zid=$(resolve_zone_id "$zone") || exit 1
    resp=$(rest_get "/zones/${zid}/dns_records?name=${fqdn}&per_page=100") || exit 1
    normalize_records_array "$resp"
    return 0
  fi

  # Tokenless fallback: dig +short or Cloudflare DoH
  if command -v dig >/dev/null 2>&1; then
    dig_out=$(dig +short "$fqdn" 2>/dev/null | sed '/^$/d' || true)
    if [ -z "$dig_out" ]; then
      echo "[]"
      return 0
    fi
    jtool=$(require_json_tool)
    if [ "$jtool" = "jq" ]; then
      printf '%s\n' "$dig_out" | jq -R --arg fqdn "$fqdn" '{name: $fqdn, content: .}' | jq -s -c '.'
    else
      printf '%s\n' "$dig_out" | python3 -c 'import sys,json; fqdn=sys.argv[1]; lines=[l.strip() for l in sys.stdin if l.strip()]; print(json.dumps([{"name":fqdn,"content":l} for l in lines]))' "$fqdn"
    fi
    return 0
  fi

  if command -v curl >/dev/null 2>&1; then
    doh_resp=$(curl -sS -H "accept: application/dns-json" "https://cloudflare-dns.com/dns-query?name=${fqdn}&type=ANY" 2>/dev/null || true)
    if [ -n "$doh_resp" ]; then
      jtool=$(require_json_tool)
      if [ "$jtool" = "jq" ]; then
        printf '%s' "$doh_resp" | jq -c '(.Answer // []) | map({name: (.name // ""), type: (.type // ""), content: (.data // "")})' 2>/dev/null || echo "[]"
      else
        printf '%s' "$doh_resp" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(json.dumps([{"name":a.get("name",""),"type":a.get("type",""),"content":a.get("data","")} for a in (d.get("Answer") or [])]))' 2>/dev/null || echo "[]"
      fi
      return 0
    fi
  fi

  echo "[]"
  return 0
}

extract_record_fields() {
  raw="$1"
  jtool=$(require_json_tool)
  if [ "$jtool" = "jq" ]; then
    printf '%s' "$raw" | jq -r '(if .result? then .result else . end) | [(.type // ""), (.content // "")] | @tsv'
  else
    printf '%s' "$raw" | python3 -c 'import sys,json; d=json.load(sys.stdin); r=d.get("result",d) if isinstance(d,dict) else {}; print("%s\t%s" % (r.get("type",""), r.get("content","")))'
  fi
}

cmd_delete() {
  [ $# -eq 3 ] || usage
  record_id="$1"
  tunnel_id="$2"
  zone="$3"
  expected_target="${tunnel_id}.cfargotunnel.com"

  record_json=""
  use_cf=0
  CF_BIN=$(find_cf 2>/dev/null || true)
  if [ -n "$CF_BIN" ]; then
    if record_json=$("$CF_BIN" dns records get -q --zone "$zone" "$record_id" 2>/dev/null) && [ -n "$record_json" ]; then
      use_cf=1
    fi
  fi

  if [ "$use_cf" -eq 0 ]; then
    if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
      echo "Note: neither cf CLI nor CLOUDFLARE_API_TOKEN is available; please delete the CNAME record ($record_id -> $expected_target) manually in the Cloudflare Dashboard." >&2
      exit 4
    fi
    zid=$(resolve_zone_id "$zone") || exit 3
    if ! record_json=$(rest_get "/zones/${zid}/dns_records/${record_id}" 2>/dev/null); then
      echo "Error: DNS record $record_id not found in zone $zone" >&2
      exit 3
    fi
  fi

  fields=$(extract_record_fields "$record_json" 2>/dev/null || true)
  rec_type=$(printf '%s' "$fields" | cut -f1)
  rec_content=$(printf '%s' "$fields" | cut -f2 | tr '[:upper:]' '[:lower:]' | sed 's/\.$//')
  expected_lower=$(printf '%s' "$expected_target" | tr '[:upper:]' '[:lower:]')

  if [ "$rec_type" != "CNAME" ] || [ "$rec_content" != "$expected_lower" ]; then
    echo "Error: refusing to delete record $record_id (type='$rec_type', content='$rec_content'); expected CNAME to '$expected_lower'" >&2
    exit 3
  fi

  if [ "$use_cf" -eq 1 ]; then
    "$CF_BIN" dns records delete -q -f --zone "$zone" "$record_id" >/dev/null 2>&1 || {
      echo "Error: cf dns records delete failed for $record_id" >&2
      exit 1
    }
  else
    zid=$(resolve_zone_id "$zone") || exit 1
    rest_delete "/zones/${zid}/dns_records/${record_id}" >/dev/null || {
      echo "Error: REST delete failed for $record_id" >&2
      exit 1
    }
  fi

  echo "deleted: $record_id ($expected_lower)"
}

cmd_routes() {
  [ $# -eq 2 ] || usage
  zone="$1"
  fqdn="$2"

  if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
    echo "Note: CLOUDFLARE_API_TOKEN is not set; skipping Workers routes check." >&2
    echo "[]"
    return 0
  fi

  zid=$(resolve_zone_id "$zone") || exit 1
  resp=$(rest_get "/zones/${zid}/workers/routes") || exit 1
  jtool=$(require_json_tool)
  if [ "$jtool" = "jq" ]; then
    printf '%s' "$resp" | jq -c --arg fqdn "$fqdn" '(.result // []) | map(select((.pattern // "") | contains($fqdn)))'
  else
    printf '%s' "$resp" | python3 -c 'import sys,json; fqdn=sys.argv[1]; d=json.load(sys.stdin); print(json.dumps([r for r in (d.get("result") or []) if fqdn in (r.get("pattern") or "")]))' "$fqdn"
  fi
}

cmd_orphans() {
  [ $# -eq 1 ] || usage
  zone="$1"

  CF_BIN=$(find_cf 2>/dev/null || true)
  records_json=""
  if [ -n "$CF_BIN" ]; then
    if out=$("$CF_BIN" dns records list -q --zone "$zone" --per-page 100 2>/dev/null); then
      if [ -n "$out" ]; then
        records_json=$(normalize_records_array "$out")
      fi
    fi
  fi

  if [ -z "$records_json" ]; then
    if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
      echo "Note: neither cf CLI nor CLOUDFLARE_API_TOKEN is available; cannot list zone DNS records for orphan detection." >&2
      exit 4
    fi
    zid=$(resolve_zone_id "$zone") || exit 1
    resp=$(rest_get "/zones/${zid}/dns_records?type=CNAME&per_page=100") || exit 1
    records_json=$(normalize_records_array "$resp")
  fi

  tunnels_json=$(cloudflared tunnel list -o json 2>/dev/null || echo "null")
  if [ "$tunnels_json" = "null" ] || [ -z "$tunnels_json" ]; then
    tunnels_json="[]"
  fi

  jtool=$(require_json_tool)
  if [ "$jtool" = "jq" ]; then
    jq -c -n --argjson recs "$records_json" --argjson tuns "$tunnels_json" '
      ($tuns | map(.id) | map(ascii_downcase)) as $active |
      $recs | map(
        select((.type // "") == "CNAME") |
        (.content // "" | ascii_downcase | sub("\\.$"; "")) as $c |
        select($c | endswith(".cfargotunnel.com")) |
        ($c | sub("\\.cfargotunnel\\.com$"; "")) as $tid |
        select(($active | index($tid)) == null) |
        {id: .id, name: .name, content: .content, tunnel_id: $tid}
      )
    '
  else
    python3 -c '
import sys, json
recs = json.loads(sys.argv[1])
tuns = json.loads(sys.argv[2]) or []
active = {str(t.get("id","")).lower() for t in tuns if t.get("id")}
out = []
for r in recs:
    if r.get("type") != "CNAME": continue
    c = (r.get("content") or "").lower().rstrip(".")
    if not c.endswith(".cfargotunnel.com"): continue
    tid = c[:-len(".cfargotunnel.com")]
    if tid not in active:
        out.append({"id": r.get("id",""), "name": r.get("name",""), "content": r.get("content",""), "tunnel_id": tid})
print(json.dumps(out))
' "$records_json" "$tunnels_json"
  fi
}

[ $# -ge 1 ] || usage
sub="$1"
shift

case "$sub" in
  lookup) cmd_lookup "$@" ;;
  delete) cmd_delete "$@" ;;
  routes) cmd_routes "$@" ;;
  orphans) cmd_orphans "$@" ;;
  -h|--help) usage ;;
  *) usage ;;
esac
