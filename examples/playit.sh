#!/usr/bin/env bash
# playit.sh - talk to playit.gg's API from a shell, the same calls ZeroOS makes.
#
# Needs: bash, curl, jq. Optional: docker (for "agent").
#
#   ./playit.sh link                     link a playit account (prints a link to open), saves the key
#   ./playit.sh agent                    start the official agent in Docker with the saved key
#   ./playit.sh info                     agent id, Premium, every tunnel this agent runs
#   ./playit.sh create NAME PORT [tcp|udp|both]   make a tunnel to 127.0.0.1:PORT, waits for its address
#   ./playit.sh list                     every tunnel on the account with its public address
#   ./playit.sh delete TUNNEL_ID         remove a tunnel
#   ./playit.sh https                    the "Website (HTTPS)" tunnels made on playit.gg for this agent
#
# The secret key is kept in ./playit-secret (or $PLAYIT_SECRET_FILE). Treat it like a password.
# PLAYIT_API changes the API address (default https://api.playit.gg), for testing.

set -euo pipefail

API="${PLAYIT_API:-https://api.playit.gg}"
SECRET_FILE="${PLAYIT_SECRET_FILE:-./playit-secret}"

die() { echo "error: $*" >&2; exit 1; }
command -v curl >/dev/null || die "curl is missing"
command -v jq >/dev/null || die "jq is missing"

secret() {
  [ -s "$SECRET_FILE" ] || die "no secret key yet: run '$0 link' first"
  tr -d ' \n\r' < "$SECRET_FILE"
}

# call PATH JSON [with-key] -> prints .data; exits with playit's own error text on failure.
call() {
  local path="$1" body="$2" auth=()
  if [ "${3:-}" = "with-key" ]; then auth=(-H "Authorization: Agent-Key $(secret)"); fi
  local out
  out=$(curl -sS -X POST "$API$path" -H "Content-Type: application/json" "${auth[@]}" --data "$body") \
    || die "couldn't reach $API"
  local status
  status=$(jq -r '.status // empty' <<<"$out" 2>/dev/null) || die "unexpected answer: $out"
  if [ "$status" != "success" ]; then
    echo "playit said ($status): $(jq -c '.data' <<<"$out")" >&2
    return 1
  fi
  jq -c '.data' <<<"$out"
}

cmd_link() {
  local code; code=$(head -c 5 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "Open this link and approve the agent:  https://playit.gg/claim/$code"
  local body; body=$(jq -nc --arg c "$code" '{code:$c, agent_type:"self-managed", version:"playit.sh 1"}')
  local last=""
  while :; do
    local state; state=$(call /claim/setup "$body" | jq -r .) || { sleep 2; continue; }
    if [ "$state" != "$last" ]; then echo "  $state"; last="$state"; fi
    case "$state" in
      UserAccepted) break ;;
      UserRejected) die "the agent was not approved on playit.gg" ;;
    esac
    sleep 2
  done
  local key=""
  for _ in $(seq 15); do
    key=$(call /claim/exchange "$(jq -nc --arg c "$code" '{code:$c}')" 2>/dev/null | jq -r '.secret_key // empty') && [ -n "$key" ] && break
    sleep 2
  done
  [ -n "$key" ] || die "approved, but playit didn't hand out the key"
  umask 077; printf '%s\n' "$key" > "$SECRET_FILE"
  echo "Linked. The secret key is in $SECRET_FILE"
}

cmd_agent() {
  command -v docker >/dev/null || die "docker is missing"
  mkdir -p ./playit-data
  docker rm -f playit >/dev/null 2>&1 || true
  docker run -d --name playit --restart unless-stopped --network host \
    -v "$(pwd)/playit-data:/var/lib/playit" \
    -e SECRET_KEY="$(secret)" ghcr.io/playit-cloud/playit-agent:latest >/dev/null
  echo "Agent started. Logs: docker logs -f playit"
}

cmd_info() {
  call /v1/agents/rundata '{}' with-key | jq '{agent_id, premium: .permissions.has_premium, account_status: .permissions.account_status,
    tunnels: [.tunnels[] | {id, name, address: .display_address, type: (.tunnel_type // "raw"), port_type,
      local: ([.agent_config.fields[] | {(.name): .value}] | add), disabled: .disabled_reason}]}'
}

# best_address: a name with a port beats a bare IP ("domain" > "auto" > "addr4" > "addr6")
best_address='[.connect_addresses[] | select(.type=="domain" or .type=="auto" or .type=="addr4" or .type=="addr6")
  | {r: ({"domain":0,"auto":1,"addr4":2,"addr6":3}[.type]), a: .value.address}] | sort_by(.r) | (.[0].a // null)'

cmd_list() {
  call /v1/tunnels/list '{}' with-key | jq "[.tunnels[] | {id, name, address: ($best_address)}]"
}

cmd_create() {
  local name="${1:?name}" port="${2:?local port}" proto="${3:-tcp}"
  case "$proto" in tcp|udp|both) ;; *) die "protocol must be tcp, udp or both" ;; esac
  # playit wants plain ASCII names of 3 to 60 characters
  name=$(jq -rn --arg n "$name" '$n | gsub("[^ -~]"; "-") | gsub(" +"; " ") | ltrimstr(" ") | rtrimstr(" ") | .[0:60]')
  while [ ${#name} -lt 3 ]; do name="$name-"; done
  local agent; agent=$(call /v1/agents/rundata '{}' with-key | jq -r .agent_id)
  local body; body=$(jq -nc --arg n "$name" --arg a "$agent" --arg p "$port" --arg t "$proto" '{
    name: $n,
    protocol: {type: "raw-ports", details: {port_type: $t, port_count: 1, software_description: $n}},
    origin: {type: "agent", data: {agent_id: $a, config: {fields: [
      {name: "local_ip", value: "127.0.0.1"}, {name: "local_port", value: $p}]}}},
    endpoint: {type: "region", details: {region: "global", port: null}},
    enabled: true}')
  local id; id=$(call /v1/tunnels/create "$body" with-key | jq -r .id)
  echo "Made tunnel $id. Waiting for its public address..." >&2
  for wait in 0 2 3 5 10 20 40; do
    sleep "$wait"
    local addr; addr=$(call /v1/tunnels/list '{}' with-key | jq -r --arg id "$id" ".tunnels[] | select(.id==\$id) | $best_address")
    if [ -n "$addr" ] && [ "$addr" != "null" ]; then jq -n --arg id "$id" --arg a "$addr" '{id:$id, address:$a}'; return; fi
  done
  jq -n --arg id "$id" '{id:$id, address:null, note:"no address yet; run list again in a minute"}'
}

cmd_delete() {
  local id="${1:?tunnel id}"
  if call /tunnels/delete "$(jq -nc --arg t "$id" '{tunnel_id:$t}')" with-key >/dev/null 2>/tmp/playit-del.$$; then
    echo "Deleted $id"
  elif grep -q TunnelNotFound /tmp/playit-del.$$; then
    echo "Already gone: $id"
  else
    cat /tmp/playit-del.$$ >&2; rm -f /tmp/playit-del.$$; exit 1
  fi
  rm -f /tmp/playit-del.$$
}

cmd_https() {
  call /v1/agents/rundata '{}' with-key | jq '[.tunnels[] | select(.tunnel_type=="https") |
    ([.agent_config.fields[] | {(.name): .value}] | add) as $f |
    {id, name, url: ("https://" + (.display_address | sub("^https?://";"") | sub("[:/].*$";""))),
     local_port: ((($f.http_port // "0") | tonumber) as $h | if $h > 0 then $h else (($f.https_port // "0") | tonumber) end),
     playit_serves_certificate: ($f.tls_termination == "letsencrypt"), disabled: .disabled_reason}]'
}

case "${1:-}" in
  link) cmd_link ;;
  agent) cmd_agent ;;
  info) cmd_info ;;
  list) cmd_list ;;
  create) shift; cmd_create "$@" ;;
  delete) shift; cmd_delete "$@" ;;
  https) cmd_https ;;
  *) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
