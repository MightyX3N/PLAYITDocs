# 7. Problems and fixes

Everything here went wrong at least once while building ZeroOS, or is an error playit can answer with.

## Errors from playit, and what to tell the user

| playit says | What it means | Tell the user |
| --- | --- | --- |
| `failed to parse body` | The request's shape is wrong. Happened when playit changed what `/v1/tunnels/create` expects. | "playit changed how tunnels are made; update the program." Then fix the body: copy what playit.gg's website sends ([6. API reference](6-api-reference.md)). |
| `InvalidAgentKey` | The key is wrong, or the agent was deleted on playit.gg. | "Link playit again." |
| `AuthRequired` | No key sent, or the call needs a website login (all `/v1/gateway/...` calls). | (a mistake in the program) |
| `AgentNotFound`, `InvalidAgentId` | The agent id is wrong or the agent is gone. | "Link playit again." |
| `AgentVersionTooOld` | The agent program is old. | Pull the agent image again and restart it. |
| `RequiresVerifiedAccount` | The account's email isn't verified. | "Verify your email on playit.gg first." |
| `RequiresPlayitPremium`, `RegionRequiresPlayitPremium`, `PublicPortRequiresPlayitPremium` | Needs Premium. | "playit only allows this with Premium." |
| `TunnelNameIsNotAscii` | Name has `·`, `é`, emoji… | (fix the name in the program) |
| `TunnelNotFound` (on delete) | Already removed. | nothing: it's what you wanted |
| HTTP 429 | Too many calls. | "playit asked us to slow down; try again in a minute." |

## Lessons

**Don't trust old notes about the API shape. Look at what the website sends.** ZeroOS's first tunnel request was built from older knowledge and got `failed to parse body`. The fix was to open playit.gg with the browser's developer tools, make a tunnel by hand and copy the body exactly. The agent's own source code was no help here: its idea of the create body is different again.

**Test against something strict.** The first version was only tested against a stand-in that accepted anything, so the broken request went out to a real user. The stand-in in [8. Testing without an account](8-testing-without-an-account.md) now refuses any field the real API doesn't have, the way playit does.

**Names must be plain ASCII, 3 to 60 characters.** ZeroOS named tunnels "ZeroOS · Jellyfin" and the `·` was refused. Replace anything outside ASCII with `-`, squeeze spaces, cut at 60, pad to 3.

**`local_port` is a string.** `"25565"`, not `25565`.

**The address comes a few seconds after the tunnel.** Don't show "no address" as an error; ask the list again a few times.

**`127.0.0.1` only works with host networking.** If the agent runs in Docker without `--network host`, every tunnel points at the agent's own container and nothing answers.

**Mount the certificate folder.** Without `-v …:/var/lib/playit`, each new agent container asks Let's Encrypt for new HTTPS certificates, and the limit is 5 per name per week.

**People delete tunnels on playit.gg.** Check the list now and then, and forget tunnels that stayed gone for a few checks in a row (not after one: playit can hiccup). See [4. Make tunnels](4-make-tunnels.md).

**Don't ask playit every few seconds.** Keep the last answer for about 20 seconds.

**An agent key can't do everything the website can.** It can't make HTTPS tunnels or list web addresses; playit's API keys only cover firewalls. Plan for the person to make HTTPS tunnels by hand and for your program to find them ([5. HTTPS addresses](5-https-addresses.md)).

**A raw tunnel to an HTTPS page gives a certificate warning.** The browser sees the app's own (self-made) certificate. That's expected; the cure is an HTTPS tunnel with `letsencrypt`.

**Apps with playit built in.** Some apps run their own playit agent inside them. Sharing such an app through your program's agent as well gives it two addresses. ZeroOS's app recipes can carry a note for this (`sharing_note`) that is shown next to the app's share switch, pointing people to the app's own sharing instead.

## Checking by hand

With the key in `$KEY`:

```sh
# Who am I, and what does this agent run?
curl -s -X POST https://api.playit.gg/v1/agents/rundata \
  -H "Content-Type: application/json" -H "Authorization: Agent-Key $KEY" -d '{}' | jq

# Every tunnel and its addresses
curl -s -X POST https://api.playit.gg/v1/tunnels/list \
  -H "Content-Type: application/json" -H "Authorization: Agent-Key $KEY" -d '{}' | jq

# Is the agent running?
docker inspect -f '{{.State.Running}}' playit
docker logs --tail 50 playit
```
