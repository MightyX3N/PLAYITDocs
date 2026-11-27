# 4. Make tunnels

Every call below is a `POST` to `https://api.playit.gg<path>` with:

```
Content-Type: application/json
Authorization: Agent-Key <secret key>
```

The answer is always `{"status": "...", "data": ...}`. Only `"status": "success"` means it worked; see [6. API reference](6-api-reference.md) for the other cases.

## 1. Find the agent id

```
POST /v1/agents/rundata
{}
```

The answer's `data.agent_id` is the agent's id. The same answer also lists the agent's tunnels, whether the account has Premium (`data.permissions.has_premium`) and the HTTPS tunnels (see [5. HTTPS addresses](5-https-addresses.md)). Ask for it fresh before making a tunnel, since the id is needed in the body.

## 2. Make the tunnel

```
POST /v1/tunnels/create
```

```json
{
  "name": "Minecraft",
  "protocol": {
    "type": "raw-ports",
    "details": {"port_type": "tcp", "port_count": 1, "software_description": "Minecraft"}
  },
  "origin": {
    "type": "agent",
    "data": {
      "agent_id": "5b1f6c0e-3f0a-4c58-9a51-0c6f2f6f1a11",
      "config": {"fields": [
        {"name": "local_ip", "value": "127.0.0.1"},
        {"name": "local_port", "value": "25565"}
      ]}
    }
  },
  "endpoint": {"type": "region", "details": {"region": "global", "port": null}},
  "enabled": true
}
```

The answer is `{"id": "<tunnel id>"}`. Keep that id: it is how you find the address and remove the tunnel later.

This is exactly the shape playit.gg's own website sends (November 2026), and it is the one that works. Every field matters:

| Field | Value | Notes |
| --- | --- | --- |
| `name` | 3 to 60 **plain ASCII** characters | `·`, `é`, emoji and the like are refused (`TunnelNameIsNotAscii`). Replace them with `-`. |
| `protocol.type` | `"raw-ports"` | |
| `protocol.details.port_type` | `"tcp"`, `"udp"` or `"both"` | Games often need `both`. |
| `protocol.details.port_count` | `1` | Higher numbers (a range of ports) exist in playit but weren't tried. |
| `protocol.details.software_description` | same rules as `name` | ZeroOS sends the name again. |
| `origin.data.agent_id` | from `rundata` | |
| `origin.data.config.fields` | `local_ip` and `local_port` | **Both values are strings**, the port too. `127.0.0.1` works because the agent runs with host networking. |
| `endpoint.details.region` | `"global"` | Free. Other regions need Premium. |
| `endpoint.details.port` | `null` | Lets playit pick the public port. A number needs Premium. |
| `enabled` | `true` | |

If the body is off in any way (a missing field, a number where a string belongs, an extra field), playit answers `failed to parse body` and nothing else. That message is the clue that the request shape is wrong, not the values.

## 3. Wait for the address

A new tunnel has no public address for the first few seconds. Ask for the list:

```
POST /v1/tunnels/list
{}
```

Each tunnel in `data.tunnels` has `id`, `name` and `connect_addresses`, a list of entries like:

```json
{"type": "auto",  "value": {"address": "something.gl.joinmc.link:12345"}}
{"type": "addr4", "value": {"address": "147.185.221.20:12345"}}
{"type": "ip4",   "value": {"address": "147.185.221.20", "default_port": 12345}}
```

Pick the address to show like this, best first:

1. `domain`: a domain name set up on the account
2. `auto`: playit's own name with the port (what people usually share)
3. `addr4`: IPv4 address with the port
4. `addr6`: IPv6 address with the port

Skip `ip4` and `ip6`: their `address` has no port.

ZeroOS asks again after 0, 2, 3, 5, 10, 20 and 40 seconds and stops as soon as every tunnel has an address. It usually arrives within the first few seconds.

An empty body `{}` gives every tunnel on the account, not only this agent's.

## 4. Remove the tunnel

```
POST /tunnels/delete
{"tunnel_id": "<tunnel id>"}
```

Note: no `/v1` in this path. If the answer is the failure `TunnelNotFound`, the tunnel is already gone (for example, someone deleted it on playit.gg), which for your program means the same as success.

## Keeping your list in step with playit

People can delete tunnels on playit.gg itself. Your program then shows an address that no longer works. ZeroOS checks `/v1/tunnels/list` regularly and forgets a tunnel only when:

- it is more than 2 minutes old (a brand-new tunnel can be missing for a moment), and
- it was missing from the list 3 checks in a row, at least 20 seconds apart.

That way a short hiccup at playit never wipes the user's shares. When it forgets one, it writes a line in its activity list saying the tunnel was deleted on playit.gg.

(This rule was tested against the stand-in API in [8. Testing without an account](8-testing-without-an-account.md), not against playit.gg itself.)

## Don't ask too often

Windows in ZeroOS refresh every few seconds; playit shouldn't be asked that often. ZeroOS keeps the last `rundata` answer for 20 seconds and reuses it, and asks again right away only after it changed something itself (made, removed, linked). playit answers HTTP 429 when asked too often; wait a minute.

## Which local port

The tunnel points at a port **on the computer the agent runs on**. For a Docker app, that is the port it is published on (`-p 20001:8096` means `20001`), not the port inside the container.
