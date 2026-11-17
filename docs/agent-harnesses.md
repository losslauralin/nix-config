# Agent Harnesses On This Checkout

`AGENTS.md` states what must hold; this file records how each harness in use
carries it out. A harness not listed here is unknown, not exempt — read its own
tooling, say what you found, and add it below.

## Handing A Build Off The Foreground

The rule is the same everywhere: a build outlasts a turn, so it does not sit in
the foreground of one. The mechanism is not.

- **Paseo** — `PASEO_AGENT_ID` is set in the shell. Hand the build to a subagent:
  `create_agent` in this workspace with `notifyOnFinish`, told to run the build,
  read any failure to its first cause, and report back. The subagent's tab holds
  the log, this conversation stays free to read, edit or answer, and the outcome
  arrives as a notification. Wait for that notification rather than polling.
- **eta** — a session running under eta starts the command without awaiting it
  and keeps the handle, so the build keeps running while the turn continues, and
  a later turn reads its exit code. Backgrounding with `&` inside a single shell
  call gives you neither: the exit code is gone and the log dies with the call.
- **Anything else** — a shell you can detach from and re-read, and say which one.

One build at a time on every harness: they contend for the same nix daemon and
eval cache, so a second queues instead of overlapping.

## Declaring Writers

Herdr and Paseo cannot see each other's agents, and neither sees an eta session.
The peer list a harness offers therefore covers its own tool and no other:

| Harness | Peer list |
|---|---|
| Herdr | `herdr agent list` |
| Paseo | `paseo list_agents --cwd` |
| eta | `list_agents`, `list_conversations` |
| anything else | none — assume another writer until the user says otherwise |

That is why `AGENTS.md` makes the split declared rather than detected: a peer
missing from this list proves nothing, and a surface nobody declared is unknown,
not empty.
