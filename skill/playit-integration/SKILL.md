---
name: playit-integration
license: Unlicense
description: Build playit.gg tunnels into a program - link a playit account with a claim code, run the official agent in Docker, create/list/delete tunnels through api.playit.gg, find Premium HTTPS tunnels. Use whenever a task touches playit.gg, playit tunnels or the playit agent.
---

# playit.gg integration

playit.gg makes a program on a home computer reachable from the internet without opening router ports. Its API has **no public documentation**. Everything here was verified against the real playit.gg in November 2026 (ZeroOS, `internal/playit/playit.go` in github.com/MightyX3N/ZeroOS). Full docs: https://mightyx3n.github.io/PLAYITDocs/

## Rules

1. Use only the request shapes in this skill. Don't invent fields. Don't copy the `/v1/tunnels/create` body from playit's Rust `api_client` crate: it differs from the shape that works.
2. `failed to parse body` means the **shape** is wrong, not the values. If playit changed it, the truth is what playit.gg's website sends (browser dev tools → Network, while making a tunnel by hand).
3. Never write a tunnel agent. Run the official image `ghcr.io/playit-cloud/playit-agent:latest`.
4. The secret key is a password: server side only, encrypted at rest if possible, never in a browser or logs.
5. HTTPS tunnels (`https://name.playit.plus`) can't be made with an agent key (`/v1/gateway/*` → `AuthRequired`; playit API keys only cover firewalls). A person makes them on playit.gg; the program finds them in `rundata`.
6. Test against a **strict** stand-in (unknown fields refused) and do one real round trip before calling it done.

## API essentials

Base `https://api.playit.gg`. All calls `POST`, JSON body (`{}` if empty), `Content-Type: application/json`. Header `Authorization: Agent-Key <key>` on everything except `/claim/*`.

Answer envelope: `{"status":"success","data":X}`, `{"status":"fail","data":"Word"}` or `{"status":"error","data":{"type":"…","message":"Word"}}`. Branch on `status`. HTTP 429 = wait a minute.

| Path | Body | `data` |
| --- | --- | --- |
| `/claim/setup` (no auth) | `{"code":"<10 hex>","agent_type":"self-managed","version":"<short>"}` | `WaitingForUserVisit` / `WaitingForUser` / `UserAccepted` / `UserRejected` |
| `/claim/exchange` (no auth) | `{"code":"<same>"}` | `{"secret_key":"<64 hex>"}`; fail `NotAccepted` = retry |
| `/v1/agents/rundata` | `{}` | `agent_id`, `tunnels[]` (this agent's, HTTPS too), `permissions.has_premium` |
| `/v1/tunnels/create` | below | `{"id":"<uuid>"}` |
| `/v1/tunnels/list` | `{}` | `tunnels[]` with `id`, `name`, `connect_addresses[]` (whole account) |
| `/tunnels/delete` (no `/v1`) | `{"tunnel_id":"<uuid>"}` | `null`; fail `TunnelNotFound` = already gone, treat as success |

Create body, exactly:

```json
{
  "name": "<ASCII 3-60>",
  "protocol": {"type": "raw-ports", "details": {"port_type": "tcp|udp|both", "port_count": 1, "software_description": "<same as name>"}},
  "origin": {"type": "agent", "data": {"agent_id": "<from rundata>", "config": {"fields": [
    {"name": "local_ip", "value": "127.0.0.1"},
    {"name": "local_port", "value": "<port as a STRING>"}]}}},
  "endpoint": {"type": "region", "details": {"region": "global", "port": null}},
  "enabled": true
}
```

- Name: replace chars outside `0x20–0x7E` with `-`, collapse spaces, cut to 60, pad with `-` to 3.
- `region` other than `global` and a numeric `port` need Premium.
- Public address: from `connect_addresses`, best `domain` > `auto` > `addr4` > `addr6`; skip `ip4`/`ip6` (no port). Empty for the first seconds: poll at 0, 2, 3, 5, 10, 20, 40 s.

## Flows

**Link:** code = hex(5 random bytes) → show `https://playit.gg/claim/<code>` → poll `/claim/setup` every 2 s (one poll at a time) until `UserAccepted` (`UserRejected` = stop) → `/claim/exchange` → store key → start agent. Fallback: user pastes a key; check it with `rundata` (`InvalidAgentKey` if wrong).

**Agent:**
```sh
docker rm -f playit
docker run -d --name playit --restart unless-stopped --network host \
  -v <persistent dir>:/var/lib/playit -e SECRET_KEY=<key> ghcr.io/playit-cloud/playit-agent:latest
```
`--network host` makes `127.0.0.1` the host. The volume keeps Let's Encrypt certificates (5 per name per week).

**Share:** `rundata.agent_id` → create (local port = the port published on the host) → keep the id → poll list for the address.
**Stop:** delete (ignore `TunnelNotFound`). **Sync:** forget a tunnel only when >2 min old and missing from the list 3 checks in a row (≥20 s apart). Cache `rundata` ~20 s; refetch after your own changes.

**HTTPS tunnels:** person on playit.gg: new tunnel → "Website (HTTPS)" → name → this agent → Http Port = app's local port → TLS Termination `letsencrypt`. Program: `rundata.tunnels` with `tunnel_type == "https"`; host = `display_address` without scheme/port/path; local port = `http_port` (or `https_port` if 0); `tls_termination == "letsencrypt"` = trusted cert; `disabled_reason` = problem; match to app by local port. Requests arrive as plain HTTP from 127.0.0.1 with `X-Forwarded-Proto: https`, `X-Forwarded-Host`, `X-Forwarded-For`, `X-Real-IP`.

## Errors → user message

| Word | Say |
| --- | --- |
| `failed to parse body` | "playit changed how tunnels are made; update the program." |
| `InvalidAgentKey`, `AgentNotFound`, `InvalidAgentId` | "Link playit again." |
| `RequiresVerifiedAccount` | "Verify your email on playit.gg first." |
| any word containing `Premium` | "playit only allows this with Premium." |
| `TunnelNameIsNotAscii` | fix the name cleanup |
| `AgentVersionTooOld` | pull the agent image again and restart it |

## Files in this skill

- `references/`: the full documentation. Read `6-api-reference.md` for exact answers and every error, `5-https-addresses.md` for HTTPS, `7-problems-and-fixes.md` before debugging, `8-testing-without-an-account.md` for the strict stand-in API.
- `scripts/playit_client.py`: Python client, standard library only (link, create, wait for address, delete, HTTPS tunnels). Copy it or read it as the reference implementation.
- `scripts/playit.sh`: the same with bash + curl + jq; good for checking an account by hand.

## Done means

Claim flow shows each state; key kept server side; agent runs with `--network host` and the certificate volume; names cleaned; `local_port` a string; address polled; `TunnelNotFound` on delete is success; website deletions noticed; HTTPS tunnels found by port; tested against a strict stand-in **and** one real link → tunnel → connect → delete.
