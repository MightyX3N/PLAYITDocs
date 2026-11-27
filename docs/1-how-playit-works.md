# 1. How playit works

playit.gg makes a program on a home computer reachable from the internet without opening ports on the router. A small program, the **agent**, runs on the computer and keeps a connection out to playit. When someone connects to the public address, playit sends the traffic down that connection, and the agent hands it to the program on the computer.

## The parts

| Part | What it is |
| --- | --- |
| **Account** | A person's playit.gg account. Free, or Premium (paid). Tunnels belong to an account. |
| **Agent** | One running copy of playit's agent program, on one computer. An account can have several agents. Each has an **agent id** (a UUID). |
| **Secret key** | The agent's password: 64 hex characters. The agent needs it to run, and your program uses the same key to call the API for that agent. Whoever has it controls the agent's tunnels. Store it like a password. |
| **Tunnel** | "Public address X goes to local address Y on agent Z". Has an id (a UUID). |
| **Claim code** | A short random code used once to link a new agent to an account (see [3. Link an account](3-link-an-account.md)). |
| **Region** | Where on playit's network the public address lives. `global` is free; picking a region is Premium. |

## Two kinds of tunnel

- **Raw tunnels** (TCP, UDP or both): playit forwards bytes. Good for games, Jellyfin, SSH, anything. The address looks like `something.gl.joinmc.link:12345` or `something.gl.at.ply.gg:12345`: a name plus a port number. Programs make these through the API.
- **Website (HTTPS) tunnels:** a real `https://name.playit.plus` address with a trusted certificate, and no port number. Premium only, and only a person can make them, on the playit.gg website. See [5. HTTPS addresses](5-https-addresses.md).

A raw tunnel pointed at a web page works, but the address is `http://name:port`. If the page itself speaks HTTPS with its own certificate, browsers warn that the certificate is not trusted, because it isn't one a browser knows.

## Who does what

- **Your program** links the account, starts the agent, and makes or removes tunnels by calling the API.
- **The agent** carries the traffic. It reads its tunnel list from playit by itself, so a tunnel made through the API starts working on its own, usually within seconds.
- **playit.gg** hands out public addresses and certificates.

```
visitor ──> playit.gg ──(connection the agent keeps open)──> agent ──> 127.0.0.1:port ──> your app
```

## What a free account can do

These are the limits seen in November 2026. playit changes them, so check playit.gg's pricing page.

- Raw TCP/UDP tunnels in the `global` region, with an address and port playit picks.
- A verified email is needed before tunnels can be made (`RequiresVerifiedAccount`).
- The number of tunnels and ports is limited. The agent's source has several names for running out (`AccountPortLimitReached`, `OverPortLimit`, `AgentOverLimit`); which one the API sends when a tunnel is made was not seen.
- Premium is needed for: picking a region (`RegionRequiresPlayitPremium`), picking the public port (`PublicPortRequiresPlayitPremium`), and HTTPS tunnels.
