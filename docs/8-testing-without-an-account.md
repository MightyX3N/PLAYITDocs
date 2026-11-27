# 8. Testing without an account

You don't want every test to make tunnels on a real account, and the people running your tests may not have one. Use a stand-in API instead, but make it **strict**: a stand-in that accepts anything lets a broken request through, which is how ZeroOS once shipped a tunnel request playit refused.

## Point your program at another address

Make the API's base address a setting. ZeroOS reads `ZEROOS_PLAYIT_API` and defaults to `https://api.playit.gg`; `examples/playit.sh` reads `PLAYIT_API`.

## ZeroOS's stand-in

ZeroOS has one in Go: [`internal/playit/playittest/fake.go`](https://github.com/MightyX3N/ZeroOS/blob/main/internal/playit/playittest/fake.go). Run it on its own with:

```sh
git clone https://github.com/MightyX3N/ZeroOS && cd ZeroOS
go run ./internal/playit/playittest/cmd/fakeplayit 127.0.0.1:9911
```

What it does, like the real one:

- answers in the `{"status": …, "data": …}` envelope;
- `/claim/setup` answers `WaitingForUserVisit`, then `WaitingForUser`, then `UserAccepted` on the following polls; `/claim/exchange` then gives a fixed secret key;
- wants `Authorization: Agent-Key <that key>` on everything else (`AuthRequired` / `InvalidAgentKey` otherwise);
- **refuses any unknown or missing field** in `/v1/tunnels/create` with `failed to parse body`;
- refuses non-ASCII names (`TunnelNameIsNotAscii`), other regions than `global` (`RegionRequiresPlayitPremium`) and wrong agent ids;
- gives each tunnel an address like `test-name.gl.at.ply.gg:30001` in `/v1/tunnels/list`, with `ip4`, `addr4` and `auto` entries;
- answers `TunnelNotFound` when deleting a tunnel twice.

Extra paths for tests, which the real API doesn't have:

| Path | Does |
| --- | --- |
| `GET /_tunnels` | lists what the pretend account holds |
| `GET /_delete?id=<tunnel id>` | removes a tunnel, as if someone deleted it on playit.gg |
| `POST /_account` `{"premium": true, "https": [{"name": "Films", "host": "films.playit.plus", "http_port": 8096, "cert": true}]}` | gives the account Premium and HTTPS tunnels, which then show in `rundata` |

## Try the example script against it

```sh
export PLAYIT_API=http://127.0.0.1:9911
./examples/playit.sh link            # finishes by itself after three polls
./examples/playit.sh create "Minecraft · Survival ✨" 25565
./examples/playit.sh list            # the name arrives as "Minecraft - Survival -"
```

## What the stand-in can't tell you

It is a model of what playit did in November 2026. It can't tell you that playit changed something. Before a release, do one real round trip by hand on a real account: link, make a tunnel, connect to its address, remove it.
