# 3. Link an account

Linking gets you the **secret key** for a new agent on the user's playit account. There are two ways. The claim link is the friendly one; pasting a key is the fallback.

## The claim link (what ZeroOS does)

This is the same flow playit's own agent uses when it prints "Open this link to finish setting up playit".

### Steps

1. **Make a claim code:** 5 random bytes written as 10 lowercase hex characters, for example `3f9a0c71be`. Keep it until linking is done.
2. **Show the user the link** `https://playit.gg/claim/<code>` (a button that opens a new tab works well). They sign in to playit.gg if needed and approve the agent.
3. **Poll** `POST https://api.playit.gg/claim/setup` every 2 seconds, without any key:

   ```json
   {"code": "3f9a0c71be", "agent_type": "self-managed", "version": "myapp 1.0"}
   ```

   The answer's `data` is one of these words:

   | `data` | Meaning | What to show |
   | --- | --- | --- |
   | `WaitingForUserVisit` | Nobody has opened the link yet. | "Open the link" |
   | `WaitingForUser` | The link is open; waiting for the user to approve. | "Approve it on playit.gg" |
   | `UserAccepted` | Approved. Go to step 4. | |
   | `UserRejected` | The user said no. Forget the code; let them start over. | "Not approved" |

4. **Get the key:** `POST https://api.playit.gg/claim/exchange` with `{"code": "3f9a0c71be"}`. The answer is `{"secret_key": "<64 hex characters>"}`. Right after approval it can still fail for a moment (`NotAccepted`); just poll again.
5. **Store the key** (encrypted, if your program has a way to), forget the code, and start the agent with it (see [2. Run the agent](2-run-the-agent.md)).

A complete answer from playit looks like this:

```json
{"status": "success", "data": "WaitingForUser"}
```

### Details that matter

- **`agent_type: "self-managed"`** makes an agent whose tunnels your program manages through the API. It is what ZeroOS uses. The other value, `assignable`, is for agents whose tunnels are assigned on the website; it wasn't tried.
- **`version`** is free text shown on playit.gg next to the agent. Keep it short: `VersionTextTooLong` exists.
- Other errors from `/claim/setup`: `InvalidCode` (not hex, or wrong length) and `CodeExpired` (start again with a new code).
- Other errors from `/claim/exchange`: `CodeNotFound`, `CodeExpired`, `UserRejected`, `NotAccepted` (not yet), `NotSetup` (call `/claim/setup` first).
- **Only one poll at a time.** If several browser tabs poll your program, let one request at a time through, or two can both reach step 4.
- The poll happens from your **server**, not from the user's browser: playit's API is called with the key afterwards, and the key should never reach a browser.

### In ZeroOS

The browser calls ZeroOS's `POST /api/sharing/claim` (makes the code, returns the link) and then `GET /api/sharing/claim` every 2 seconds (ZeroOS calls `/claim/setup` and, when approved, `/claim/exchange`). The answer to the browser is just `waiting`, `approve`, `linked` or `rejected`.

## Pasting a key (fallback)

A user who already has an agent key (from playit.gg's Docker setup wizard, or from another agent's `playit.toml`) can paste it. Check it by calling `POST /v1/agents/rundata` with it: a real key answers with an agent id, a wrong one gives `InvalidAgentKey`.

A key belongs to one agent. Running the same key on two computers at once was not tried; avoid it, since both would claim to be the same agent.

## Unlinking

Stop and remove the agent container, then forget the key. The tunnels stay on the playit account and keep their addresses; remove them first (see [4. Make tunnels](4-make-tunnels.md)) if they should go too. The agent itself can be deleted on playit.gg.
