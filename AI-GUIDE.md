# playit.gg integration: guide for an AI

Everything needed to build playit.gg into a program, on one page. Verified against the real playit.gg in November 2026 by ZeroOS (Go, `internal/playit/playit.go` in [MightyX3N/ZeroOS](https://github.com/MightyX3N/ZeroOS)). Longer explanations are in `docs/`; working code is in `examples/playit.sh` (bash) and `examples/playit_client.py` (Python, standard library).

## Rules (read first)

1. playit has **no public API docs**. Use only the request shapes on this page. Do not invent fields, do not copy shapes from the agent's Rust `api_client` (its `/v1/tunnels/create` body differs and was not the working one), do not guess.
2. If a call answers `failed to parse body`, the **shape** is wrong, not the values. Fix by matching the body below exactly; if playit changed it, the source of truth is what playit.gg's website sends (browser developer tools → Network, while making a tunnel by hand).
3. Never write a tunnel agent. Run the official one: `ghcr.io/playit-cloud/playit-agent:latest`.
4. The secret key is a password. Keep it on the server side, encrypted at rest if possible, never in a browser, never in logs.
5. Test against a **strict** stand-in (unknown fields → `failed to parse body`), plus one real round trip before release. A permissive mock let a broken request ship once.
6. HTTPS (`https://x.playit.plus`) tunnels **cannot** be made with an agent key. Don't try `/v1/gateway/*` (answers `AuthRequired`) or API keys (firewall scopes only). A person makes them on playit.gg; the program finds them in `rundata`.

## Terms

account (free/Premium) → has agents → each agent has `agent_id` (UUID) and a secret key (64 hex chars) → tunnels (UUID) map a public address to `local_ip:local_port` on that agent's computer.

## Calls

Base `https://api.playit.gg`. All `POST`, JSON body (`{}` if empty), `Content-Type: application/json`. Auth header `Authorization: Agent-Key <key>` on everything except `/claim/*`.

Envelope: `{"status":"success","data":X}` | `{"status":"fail","data":"Word"}` | `{"status":"error","data":{"type":"…","message":"Word"}}`. Branch on `status` only. HTTP 429 = slow down.

| Path | Body | `data` on success |
| --- | --- | --- |
| `/claim/setup` (no auth) | `{"code":"<10 hex>","agent_type":"self-managed","version":"<short text>"}` | `"WaitingForUserVisit"` \| `"WaitingForUser"` \| `"UserAccepted"` \| `"UserRejected"` |
| `/claim/exchange` (no auth) | `{"code":"<same>"}` | `{"secret_key":"<64 hex>"}` (fail `NotAccepted` = not yet, retry) |
| `/v1/agents/rundata` | `{}` | `{"agent_id","tunnels":[…],"pending","notices","permissions":{"is_self_managed","has_premium","account_status"}}` |
| `/v1/tunnels/create` | see below | `{"id":"<tunnel uuid>"}` |
| `/v1/tunnels/list` | `{}` | `{"tunnels":[{"id","name","connect_addresses":[{"type","value":{"address",…}}]}]}` (every tunnel on the account) |
| `/tunnels/delete` (no `/v1`) | `{"tunnel_id":"<uuid>"}` | `null`; fail `TunnelNotFound` = already gone, treat as success |

### `/v1/tunnels/create` body (exact)

```json
{
  "name": "<ASCII 3-60>",
  "protocol": {"type": "raw-ports", "details": {"port_type": "tcp|udp|both", "port_count": 1, "software_description": "<same as name>"}},
  "origin": {"type": "agent", "data": {"agent_id": "<from rundata>", "config": {"fields": [
    {"name": "local_ip", "value": "127.0.0.1"},
    {"name": "local_port", "value": "<port AS A STRING>"}]}}},
  "endpoint": {"type": "region", "details": {"region": "global", "port": null}},
  "enabled": true
}
```

Name cleanup: replace every char outside `0x20–0x7E` with `-`, collapse spaces, trim, cut to 60, pad with `-` to 3.

Create fails: `TunnelNameIsNotAscii`, `TunnelNameTooLong`, `InvalidTunnelConfig`, `AgentNotFound`, `InvalidAgentId`, `AgentVersionTooOld`, `RequiresVerifiedAccount`, `RequiresPlayitPremium`, `RegionRequiresPlayitPremium` (region ≠ global), `PublicPortRequiresPlayitPremium` (port ≠ null), `InvalidPortCount`.

### Picking the public address

From `connect_addresses`, best first: `domain` > `auto` > `addr4` > `addr6`. Skip `ip4`/`ip6` (address without port). Empty for the first seconds after create: poll at 0, 2, 3, 5, 10, 20, 40 s.

## Flows

**Link (claim):**
```
code = hex(5 random bytes)
show user https://playit.gg/claim/<code>
loop every 2s: s = /claim/setup{code, "self-managed", version}
  UserAccepted -> break;  UserRejected -> stop, forget code
key = /claim/exchange{code}.secret_key   (retry on NotAccepted)
store key; start agent
```
Serialize polls (one at a time). Fallback: user pastes a key; validate with `/v1/agents/rundata` (`InvalidAgentKey` if wrong).

**Agent (Docker):**
```
docker rm -f playit
docker run -d --name playit --restart unless-stopped --network host \
  -v <persistent dir>:/var/lib/playit -e SECRET_KEY=<key> ghcr.io/playit-cloud/playit-agent:latest
```
`--network host` is required for `local_ip 127.0.0.1` to mean the host. The volume keeps Let's Encrypt certs (5 per name per week). Running check: `docker inspect -f '{{.State.Running}}' playit` = `true`. Alternative: `SECRET_KEY_FILE`. Debian package: `apt install playit` from `https://playit-cloud.github.io/ppa/data` (key in `/etc/playit/playit.toml`).

**Share an app:** `agent_id = rundata.agent_id` → create (local_port = the port published on the host, not the container port) → keep tunnel id → poll list for address → show it.

**Stop sharing:** `/tunnels/delete` (ignore `TunnelNotFound`) → forget the id.

**Stay in sync:** every minute-ish, `/v1/tunnels/list`; forget a tunnel only if it is >2 min old and missing 3 checks in a row (≥20 s apart). Cache `rundata` for ~20 s; refetch immediately after your own changes.

**Unlink:** remove the agent container, forget the key. Tunnels stay on the account unless deleted first.

## HTTPS tunnels (Premium, made by a person)

User steps on playit.gg: new tunnel → type "Website (HTTPS)" → name (becomes `<name>.playit.plus`; accounts have few of these, reuse is normal) → choose this agent → Http Port = app's local port → TLS Termination = `letsencrypt` → save.

Program: in `rundata.tunnels`, take `tunnel_type == "https"`. Fields from `agent_config.fields[]` (`{name,value}` strings):
- host = `display_address` without scheme, `:port`, path → URL `https://<host>`
- local port = `http_port`, or `https_port` if `http_port` is `0`
- `tls_termination == "letsencrypt"` → trusted cert served by playit
- `disabled_reason != null` → show it as the problem
- match to app by local port

Requests then reach `127.0.0.1:<http_port>` as plain HTTP from the agent with `X-Forwarded-Proto: https`, `X-Forwarded-Host`, `X-Forwarded-For`, `X-Real-IP` (all set by playit; visitor's own copies replaced). `http://` is redirected to `https://` by playit. WebSockets pass.

## Error → user message

| Word | Say |
| --- | --- |
| `failed to parse body` | "playit changed how tunnels are made; update the program." |
| `InvalidAgentKey`, `AgentNotFound`, `InvalidAgentId` | "Link playit again." |
| `RequiresVerifiedAccount` | "Verify your email on playit.gg first." |
| any word containing `Premium` | "playit only allows this with Premium." |
| `AgentVersionTooOld` | restart agent with a freshly pulled image |
| HTTP 429 | "Try again in a minute." |
| network error | "Couldn't reach playit.gg. Check that this computer is online." |

## Checklist before calling it done

- [ ] Claim flow shows the link, reflects each state, survives several tabs polling.
- [ ] Key stored encrypted / not exposed to the browser.
- [ ] Agent runs with `--network host` and the `/var/lib/playit` volume; restarted on boot; replaced when the key changes.
- [ ] Tunnel names cleaned to ASCII 3–60; `local_port` sent as a string.
- [ ] Address polled after create; `ip4`/`ip6` skipped.
- [ ] Delete treats `TunnelNotFound` as success.
- [ ] Tunnels deleted on the website are noticed (3 misses, >2 min old).
- [ ] `rundata` cached ~20 s.
- [ ] HTTPS tunnels found by port; certificate state and `disabled_reason` shown.
- [ ] Tested against a strict stand-in AND one real link → tunnel → connect → delete.

## Stand-in API for tests

`go run ./internal/playit/playittest/cmd/fakeplayit 127.0.0.1:9911` in the ZeroOS repo; point the program's base URL at it. Claim accepts on the 3rd poll; key `0123…cdef` (64 chars, see `fake.go`); strict body checking; extras: `GET /_tunnels`, `GET /_delete?id=`, `POST /_account {"premium":bool,"https":[{"name","host","http_port","cert"}]}`.
