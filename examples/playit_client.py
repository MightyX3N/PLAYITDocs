"""A small playit.gg API client in plain Python (standard library only).

The same calls ZeroOS makes. Use it as a reference or copy it into a project.

    from playit_client import Playit, link

    key = link(lambda url: print("Open and approve:", url))    # once; store the key safely
    p = Playit(key)
    t = p.create_tunnel("Minecraft", 25565, "tcp")
    print(p.wait_for_address(t))                               # something.gl.joinmc.link:12345
    p.delete_tunnel(t)

PLAYIT_API in the environment changes the base address (for testing).
"""

import json
import os
import re
import secrets
import time
import urllib.request

API = os.environ.get("PLAYIT_API", "https://api.playit.gg")


class PlayitError(Exception):
    """playit answered "fail" or "error". .word is playit's own word, e.g. "TunnelNotFound"."""

    def __init__(self, status, data):
        self.status, self.data = status, data
        self.word = data.get("message") if isinstance(data, dict) else data
        super().__init__(f"playit said {status}: {self.word}")


def call(path, body=None, key=None):
    """POST to the API and return the answer's "data"; raise PlayitError otherwise."""
    req = urllib.request.Request(API + path, data=json.dumps(body or {}).encode(), method="POST",
                                 headers={"Content-Type": "application/json"})
    if key:
        req.add_header("Authorization", "Agent-Key " + key.strip())
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        if e.code == 429:
            raise PlayitError("error", "TooManyRequests") from None
        raw = e.read()
    answer = json.loads(raw)
    if answer.get("status") != "success":
        raise PlayitError(answer.get("status"), answer.get("data"))
    return answer.get("data")


def link(show_link, version="playit_client.py 1", every=2.0, give_up_after=900):
    """Link a playit account: show_link(url) must show the URL to the user. Returns the secret key."""
    code = secrets.token_hex(5)
    show_link(f"https://playit.gg/claim/{code}")
    end = time.time() + give_up_after
    while time.time() < end:
        state = call("/claim/setup", {"code": code, "agent_type": "self-managed", "version": version})
        if state == "UserRejected":
            raise PlayitError("fail", "UserRejected")
        if state == "UserAccepted":
            for _ in range(15):
                try:
                    return call("/claim/exchange", {"code": code})["secret_key"]
                except PlayitError as e:
                    if e.word != "NotAccepted":
                        raise
                    time.sleep(every)
            raise PlayitError("fail", "NotAccepted")
        time.sleep(every)
    raise PlayitError("fail", "CodeExpired")


def ascii_name(name):
    """playit wants plain ASCII names of 3 to 60 characters."""
    n = re.sub(r"[^ -~]", "-", name)
    n = " ".join(n.split())[:60].strip()
    return n.ljust(3, "-")


RANK = {"domain": 0, "auto": 1, "addr4": 2, "addr6": 3}


class Playit:
    def __init__(self, key):
        self.key = key

    def rundata(self):
        """agent_id, this agent's tunnels (HTTPS ones too) and permissions.has_premium."""
        return call("/v1/agents/rundata", {}, self.key)

    def create_tunnel(self, name, local_port, proto="tcp"):
        """Make a tunnel to 127.0.0.1:local_port. proto: tcp, udp or both. Returns its id."""
        if proto not in ("tcp", "udp", "both"):
            raise ValueError("proto must be tcp, udp or both")
        name = ascii_name(name)
        agent_id = self.rundata()["agent_id"]
        body = {
            "name": name,
            "protocol": {"type": "raw-ports", "details": {"port_type": proto, "port_count": 1, "software_description": name}},
            "origin": {"type": "agent", "data": {"agent_id": agent_id, "config": {"fields": [
                {"name": "local_ip", "value": "127.0.0.1"},
                {"name": "local_port", "value": str(local_port)},
            ]}}},
            "endpoint": {"type": "region", "details": {"region": "global", "port": None}},
            "enabled": True,
        }
        return call("/v1/tunnels/create", body, self.key)["id"]

    def addresses(self):
        """{tunnel id: best public address or None} for every tunnel on the account."""
        out = {}
        for t in call("/v1/tunnels/list", {}, self.key)["tunnels"]:
            best = sorted((RANK[c["type"]], c["value"]["address"]) for c in t.get("connect_addresses", [])
                          if c.get("type") in RANK and c.get("value", {}).get("address"))
            out[t["id"]] = best[0][1] if best else None
        return out

    def wait_for_address(self, tunnel_id):
        """A new tunnel's address shows up a few seconds after it is made."""
        for wait in (0, 2, 3, 5, 10, 20, 40):
            time.sleep(wait)
            addr = self.addresses().get(tunnel_id)
            if addr:
                return addr
        return None

    def delete_tunnel(self, tunnel_id):
        """Remove a tunnel. Already gone counts as done."""
        try:
            call("/tunnels/delete", {"tunnel_id": tunnel_id}, self.key)
        except PlayitError as e:
            if e.word != "TunnelNotFound":
                raise

    def https_tunnels(self):
        """Website (HTTPS) tunnels made on playit.gg for this agent: url, local port, whether playit serves the certificate."""
        out = []
        for t in self.rundata()["tunnels"]:
            if t.get("tunnel_type") != "https":
                continue
            f = {x["name"]: x["value"] for x in t.get("agent_config", {}).get("fields", [])}
            host = re.sub(r"^https?://", "", t["display_address"]).split("/")[0].split(":")[0].lower().rstrip(".")
            port = int(f.get("http_port") or 0) or int(f.get("https_port") or 0)
            out.append({"id": t["id"], "name": t["name"], "url": "https://" + host, "local_port": port,
                        "certificate": f.get("tls_termination") == "letsencrypt", "problem": t.get("disabled_reason")})
        return out


if __name__ == "__main__":  # a quick round trip, e.g. against the stand-in API
    key = link(lambda url: print("Open and approve:", url), every=0.1)
    p = Playit(key)
    tid = p.create_tunnel("Minecraft · Survival ✨", 25565, "both")
    print("tunnel", tid, "at", p.wait_for_address(tid))
    p.delete_tunnel(tid)
    p.delete_tunnel(tid)
    print("https tunnels:", p.https_tunnels())
