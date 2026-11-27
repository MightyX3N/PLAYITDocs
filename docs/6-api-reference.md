# 6. API reference

Base address: `https://api.playit.gg`. Every call is a `POST` with a JSON body (send `{}` when there is nothing to say) and `Content-Type: application/json`.

**Status** says how each call is known to work:

- **used**: ZeroOS made this call against the real playit.gg in November 2026 and it worked.
- **source**: seen in the agent's source code only.

## Authentication

| Call | Header |
| --- | --- |
| `/claim/setup`, `/claim/exchange` | none |
| everything else here | `Authorization: Agent-Key <secret key>` |

The key is trimmed of spaces and line breaks before use.

## The answer envelope

Every answer has the same outside:

```json
{"status": "success", "data": <the answer>}
{"status": "fail",    "data": "TunnelNotFound"}
{"status": "error",   "data": {"type": "validation", "message": "failed to parse body"}}
{"status": "error",   "data": {"type": "auth", "message": "InvalidAgentKey"}}
```

- `success`: it worked; `data` is the answer.
- `fail`: a known "no" from this call; `data` is one word (see each call).
- `error`: something more general (bad body, bad key, unknown path). The word is in `data.message`.

HTTP 429 means too many calls; wait a minute.

Decide by `status` in the body, not by the HTTP status code.

---

## `/claim/setup`: wait for the user to approve

Status: **used**. No key.

```json
{"code": "3f9a0c71be", "agent_type": "self-managed", "version": "myapp 1.0"}
```

| Field | |
| --- | --- |
| `code` | 10 lowercase hex characters you made up (5 random bytes) |
| `agent_type` | `"self-managed"` (your program manages its tunnels) or `"assignable"` |
| `version` | short free text shown on playit.gg |

`data`: `"WaitingForUserVisit"`, `"WaitingForUser"`, `"UserAccepted"` or `"UserRejected"`.

Fails: `InvalidCode`, `CodeExpired`, `VersionTextTooLong`.

## `/claim/exchange`: get the secret key

Status: **used**. No key.

```json
{"code": "3f9a0c71be"}
```

`data`: `{"secret_key": "<64 hex characters>"}`

Fails: `CodeNotFound`, `CodeExpired`, `UserRejected`, `NotAccepted` (not approved yet: try again shortly), `NotSetup`.

## `/v1/agents/rundata`: this agent, its tunnels, the account

Status: **used**.

```json
{}
```

`data`:

```json
{
  "agent_id": "5b1f6c0e-3f0a-4c58-9a51-0c6f2f6f1a11",
  "tunnels": [
    {
      "id": "…", "internal_id": 5000, "name": "Minecraft",
      "display_address": "something.gl.joinmc.link:12345",
      "port_type": "tcp", "port_count": 1,
      "tunnel_type": null, "tunnel_type_display": "TCP",
      "agent_config": {"fields": [{"name": "local_ip", "value": "127.0.0.1"}, {"name": "local_port", "value": "25565"}]},
      "disabled_reason": null
    }
  ],
  "pending": [],
  "notices": [],
  "permissions": {"is_self_managed": true, "has_premium": false, "account_status": "verified"}
}
```

- `tunnels` are the ones this agent runs. HTTPS tunnels are in it too, with `tunnel_type: "https"`; see [5. HTTPS addresses](5-https-addresses.md).
- `permissions.has_premium` tells whether the account has Premium.
- `disabled_reason` is `null`, or why playit switched the tunnel off.

## `/v1/tunnels/create`: make a tunnel

Status: **used**. Body (every field required; see [4. Make tunnels](4-make-tunnels.md) for each one):

```json
{
  "name": "Minecraft",
  "protocol": {"type": "raw-ports", "details": {"port_type": "tcp", "port_count": 1, "software_description": "Minecraft"}},
  "origin": {"type": "agent", "data": {"agent_id": "<agent id>", "config": {"fields": [
    {"name": "local_ip", "value": "127.0.0.1"}, {"name": "local_port", "value": "25565"}]}}},
  "endpoint": {"type": "region", "details": {"region": "global", "port": null}},
  "enabled": true
}
```

`data`: `{"id": "<tunnel id>"}`

Fails (from the agent's source; the ones marked * were seen for real):

| Word | Meaning |
| --- | --- |
| `TunnelNameIsNotAscii`* | the name has a character outside plain ASCII |
| `TunnelNameTooLong` | name over 60 characters |
| `InvalidTunnelConfig` | the tunnel's settings were refused (ZeroOS keeps names at 3 characters or more to be safe) |
| `AgentNotFound`, `InvalidAgentId` | wrong agent id, or the agent was deleted on playit.gg |
| `AgentVersionTooOld` | the agent program needs updating |
| `RequiresVerifiedAccount` | the account's email isn't verified |
| `RequiresPlayitPremium`, `RegionRequiresPlayitPremium`, `PublicPortRequiresPlayitPremium` | needs Premium |
| `InvalidPortCount` | bad `port_count` |

And as an `error`: `failed to parse body`* when the body's shape is wrong.

## `/v1/tunnels/list`: every tunnel and its public address

Status: **used**.

```json
{}
```

`data`:

```json
{"tunnels": [
  {"id": "…", "name": "Minecraft", "connect_addresses": [
    {"type": "ip4",   "value": {"address": "147.185.221.20", "default_port": 12345}},
    {"type": "addr4", "value": {"address": "147.185.221.20:12345"}},
    {"type": "auto",  "value": {"address": "something.gl.joinmc.link:12345"}}
  ]}
]}
```

Show, best first: `domain`, `auto`, `addr4`, `addr6`. Skip `ip4`/`ip6` (no port in `address`). `connect_addresses` is empty for a few seconds after a tunnel is made. Entries can carry more fields than shown (for example `source`); ignore what you don't need.

## `/tunnels/delete`: remove a tunnel

Status: **used**. No `/v1` in the path.

```json
{"tunnel_id": "<tunnel id>"}
```

`data`: `null`. Fails: `TunnelNotFound` (already gone: treat as success).

---

## Other calls that exist

Seen in the agent's source (`packages/api_client/src/api.rs`), **not tried**: `/tunnels/rename`, `/tunnels/enable`, `/tunnels/update`, `/tunnels/firewall/assign`, `/tunnels/ratelimit`, `/tunnels/proxy/set`, `/agents/rename`, `/agents/routing/get`, `/agents/routing/set`, `/v1/tunnels/config`, `/v1/tunnels/propset`, `/v1/schemas/get`, `/query/region`, `/info/pops`.

The agent's source also has its own idea of the `/v1/tunnels/create` body (`ports` / `origin` / `enabled`). That is not the shape above; the shape above is the one that worked. If playit changes it again, open playit.gg in a browser, make a tunnel with the browser's developer tools open (Network tab), and copy the body the website sends.

Calls under `/v1/gateway/` (web addresses) answer `AuthRequired` to an agent key.
