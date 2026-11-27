# PLAYITDocs

**Read it as a website: <https://mightyx3n.github.io/PLAYITDocs/>**

How to put [playit.gg](https://playit.gg) inside your own program: link a playit account, run the agent, make tunnels from code, and find the HTTPS addresses. Everything here was worked out while building playit into [ZeroOS](https://github.com/MightyX3N/ZeroOS), and was used against the real playit.gg in November 2026.

playit has no public documentation for its API. What is written here comes from three places:

- the official agent's source code ([playit-cloud/playit-agent](https://github.com/playit-cloud/playit-agent), BSD-2-Clause);
- what playit.gg's own website sends when you click around on it;
- trying it: ZeroOS linked a real account, made real tunnels and found real HTTPS addresses with these exact calls.

Where something was only seen in the source and not tried, the page says so.

## Where to start

| You want to... | Read |
| --- | --- |
| understand what the parts are (account, agent, tunnel, key) | [1. How playit works](docs/1-how-playit-works.md) |
| run the agent on a server or next to Docker apps | [2. Run the agent](docs/2-run-the-agent.md) |
| let a user link their playit account from your program | [3. Link an account](docs/3-link-an-account.md) |
| make, list and remove tunnels from code | [4. Make tunnels](docs/4-make-tunnels.md) |
| give an app a trusted `https://` address | [5. HTTPS addresses](docs/5-https-addresses.md) |
| look up one API call exactly | [6. API reference](docs/6-api-reference.md) |
| fix an error, or avoid the mistakes already made once | [7. Problems and fixes](docs/7-problems-and-fixes.md) |
| test your program without a playit account | [8. Testing without an account](docs/8-testing-without-an-account.md) |
| hand all of this to an AI | [AI-GUIDE.md](AI-GUIDE.md) (everything on one page) |

## Try it from a shell

[`examples/playit.sh`](examples/playit.sh) does every step with `curl` and `jq`:

```sh
./examples/playit.sh link                 # prints a playit.gg link; open it and approve
./examples/playit.sh agent                # starts the official agent in Docker
./examples/playit.sh create "Minecraft" 25565
# {"id": "…", "address": "something.gl.joinmc.link:12345"}
./examples/playit.sh list
./examples/playit.sh delete <tunnel id>
```

[`examples/playit_client.py`](examples/playit_client.py) is the same in Python, standard library only, ready to copy into a project.

Both were run against the stand-in API from [8. Testing without an account](docs/8-testing-without-an-account.md).

## As a skill for Claude

[`playit-integration.skill`](https://github.com/MightyX3N/PLAYITDocs/releases/download/skill/playit-integration.skill) packs all of this as a skill: the rules and API on one page, the full docs as references and both example clients as scripts. Add it in Claude under Settings › Capabilities › Skills, and Claude uses it whenever a task touches playit. It is rebuilt from these docs on every change ([source](https://github.com/MightyX3N/PLAYITDocs/tree/main/skill/playit-integration)).

## The short version

1. **Link:** make a random code, show the user `https://playit.gg/claim/<code>`, poll `POST /claim/setup` until it says `UserAccepted`, then `POST /claim/exchange` gives you the agent's **secret key**.
2. **Agent:** run `ghcr.io/playit-cloud/playit-agent` with `--network host` and `SECRET_KEY=<key>`. It carries the traffic; your program never does.
3. **Tunnels:** with the header `Authorization: Agent-Key <key>`, `POST /v1/agents/rundata` gives the agent id, `POST /v1/tunnels/create` makes a tunnel to `127.0.0.1:<port>`, `POST /v1/tunnels/list` gives its public address a few seconds later, `POST /tunnels/delete` removes it.
4. **HTTPS:** playit only lets a person make "Website (HTTPS)" tunnels (Premium), on playit.gg. Your program finds them in `rundata` and matches them to an app by local port.

## Licence

Public domain ([Unlicense](https://github.com/MightyX3N/PLAYITDocs/blob/main/UNLICENSE)): copy any of it, code included, into anything.
