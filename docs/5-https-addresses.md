# 5. HTTPS addresses

A raw tunnel gives `http://something.gl.at.ply.gg:12345`: a port number in the address, and no trusted certificate. For a web app people log in to, you want `https://films.playit.plus` with a certificate browsers trust. playit calls this a **Website (HTTPS)** tunnel.

## The catch: a program can't make them

In November 2026:

- HTTPS tunnels need **Premium**.
- They can't be made with the agent's secret key. playit's endpoints for web addresses (`/v1/gateway/...`) answer `AuthRequired` to an agent key: they only take a logged-in website session.
- playit's **API keys** (made on playit.gg under the account's settings) only cover firewall rules, not tunnels or domains.
- `/domains/list` with the agent key answered with an empty list on an account that had playit.plus names.

So a person makes the HTTPS tunnel on playit.gg, and your program **finds** it. This is what ZeroOS calls a "Secure address".

## What the person does on playit.gg

Tell them exactly this (ZeroOS shows these steps next to each app):

1. On playit.gg, make a new tunnel of type **Website (HTTPS)**.
2. Pick a name (it becomes `<name>.playit.plus`), or one they already have. The account this was tried on could only make 3 such names, so reusing one is normal.
3. Choose the agent that runs on this computer.
4. Set **Http Port** to the app's local port (for example `20001`).
5. Set **TLS Termination** to `letsencrypt`, so playit gets a trusted certificate and serves it.
6. Save. The certificate takes a minute or two the first time.

## How your program finds it

`POST /v1/agents/rundata` (with the agent key) lists every tunnel this agent runs, HTTPS ones included. An HTTPS tunnel looks like this:

```json
{
  "id": "1b6e…",
  "name": "Films",
  "display_address": "films.playit.plus",
  "tunnel_type": "https",
  "tunnel_type_display": "HTTPs",
  "port_type": "tcp",
  "port_count": 2,
  "disabled_reason": null,
  "agent_config": {"fields": [
    {"name": "http_port", "value": "20001"},
    {"name": "https_port", "value": "0"},
    {"name": "local_ip", "value": "127.0.0.1"},
    {"name": "tls_termination", "value": "letsencrypt"}
  ]}
}
```

To use it:

1. Keep tunnels whose `tunnel_type` is `"https"`. Raw tunnels have `null` there.
2. **The name:** take `display_address`, drop any `https://`, any `:port` and any `/path`. That gives `films.playit.plus`; the address to show is `https://films.playit.plus`.
3. **The local port:** `http_port`. If it is `0`, `https_port`. (That is the agent's own rule: requests go to the HTTP port, or to the HTTPS port when the HTTP port is 0.)
4. **The certificate:** if `tls_termination` is `letsencrypt`, playit serves a trusted certificate. If not, visitors get whatever certificate the app itself has, which is usually untrusted.
5. **Problems:** if `disabled_reason` isn't `null`, playit has switched the tunnel off; show that text.
6. **Match it to an app by local port**: the app whose port is `http_port` gets this address.

Ask again now and then (ZeroOS does every minute, and whenever its sharing window is open), so a tunnel made on the website shows up without a restart.

## What the app sees

With `tls_termination` set to `letsencrypt`, the agent on this computer decrypts the request and passes it on as plain HTTP to `127.0.0.1:<http_port>`, adding:

- `X-Forwarded-Proto: https`
- `X-Forwarded-Host: films.playit.plus`
- `X-Forwarded-For` and `X-Real-IP`: the visitor's address. Any of these headers the visitor sends are replaced, so the app can trust them.

Plain `http://` visits to the name are redirected to `https://` by playit. WebSockets work.

ZeroOS uses this to recognize visitors who came through the HTTPS tunnel: the request comes from `127.0.0.1` (the agent) and carries `X-Forwarded-Proto: https`.

## Keep the certificates

The agent stores certificates in `/var/lib/playit/certs` in Docker. Mount that folder (see [2. Run the agent](2-run-the-agent.md)), or every new agent container asks Let's Encrypt again, and Let's Encrypt allows only 5 certificates for the same name per week.

## When there is no HTTPS tunnel

ZeroOS also lets people reach ZeroOS itself from outside on a free account: it makes a raw TCP tunnel to a second port where ZeroOS speaks HTTPS with a certificate it made itself. Passwords are encrypted on the way, but browsers warn the first time because they don't know that certificate. The HTTPS tunnel above is the way to get rid of the warning.

## Guarding an app's secure address

If your program lets the user turn outside access off, remember that the HTTPS tunnel on playit.gg still exists and still points at the app. ZeroOS refuses requests that arrive with the secure tunnel's name as `Host` while outside access is off, with a plain message saying how to turn it on.
