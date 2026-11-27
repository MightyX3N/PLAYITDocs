# 2. Run the agent

The agent is playit's own program. Don't write your own: it speaks playit's tunnel protocol, renews certificates and reconnects by itself. Your program only starts it with the right secret key.

The commands below are from the agent's own README ([playit-cloud/playit-agent](https://github.com/playit-cloud/playit-agent)), checked November 2026.

## In Docker (what ZeroOS does)

```sh
docker run -d --name playit --restart unless-stopped --network host \
  -v /var/lib/myapp/playit:/var/lib/playit \
  -e SECRET_KEY=<the 64-character secret key> \
  ghcr.io/playit-cloud/playit-agent:latest
```

Why each part:

- **`--network host`**: tunnels point at `127.0.0.1:<port>`. With host networking that means the computer itself, so the agent reaches every program on it, including Docker containers through their published ports. With Docker's normal bridge network, `127.0.0.1` would be the agent's own container and nothing would answer.
- **`-v …:/var/lib/playit`**: the agent keeps the Let's Encrypt certificates of HTTPS tunnels in `/var/lib/playit/certs`. Without a volume they are lost every time the container is made again, and Let's Encrypt only gives out 5 certificates for the same name per week.
- **`--restart unless-stopped`**: it comes back after a reboot.
- **`SECRET_KEY`**: the key from linking. `SECRET_KEY_FILE=/path/in/container` reads it from a mounted file instead, if you'd rather not have it in the container's settings.

Useful extras: `-e PLAYIT_LOG=debug` for detailed logs; `docker logs -f playit` to watch it.

### Starting it from a program

ZeroOS removes any old container and makes a new one each time it starts the agent or the key changes. It also labels the container so it can find it again:

```sh
docker rm -f zeroos-playit
docker run -d --name zeroos-playit --restart unless-stopped --net=host \
  --label zeroos.system=playit -v <data>/playit:/var/lib/playit \
  -e SECRET_KEY=<key> ghcr.io/playit-cloud/playit-agent:latest
```

To tell whether it runs: `docker inspect -f '{{.State.Running}}' zeroos-playit` prints `true`.

When ZeroOS starts, it checks that the agent runs, and that it has the certificate folder mounted (an older ZeroOS made it without one); if not, it makes it again.

## Without Docker

On Debian or Ubuntu, from playit's own package repository:

```sh
curl -SsL https://playit-cloud.github.io/ppa/key.gpg | gpg --dearmor | sudo tee /etc/apt/trusted.gpg.d/playit.gpg >/dev/null
echo "deb [signed-by=/etc/apt/trusted.gpg.d/playit.gpg] https://playit-cloud.github.io/ppa/data ./" | sudo tee /etc/apt/sources.list.d/playit-cloud.list
sudo apt update
sudo apt install playit
```

This installs a system service. Its key is in `/etc/playit/playit.toml` and certificates in `/etc/playit/certs`. Windows (`winget install DevelopedMethods.playit`) and macOS have installers too; see the agent's README.

For a program that manages playit for its user, Docker is simpler: one command, nothing installed on the system, and the key is passed in rather than kept in a config file the program doesn't own.

## Checking it works

1. `docker logs playit` should show it connecting, with no key errors.
2. `POST /v1/agents/rundata` with the key answers with the agent id (see [6. API reference](6-api-reference.md)).
3. The agent shows as online on playit.gg under the account's agents.
