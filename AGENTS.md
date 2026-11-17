# NixOS Configuration Agent Guide

Personal NixOS + Home Manager config on **denful/den** + **flake-parts**.
Local namespace: **`lossilk`** (`modules/den/default.nix`).

- **`CONTEXT.md`** is the terminology and placement glossary — read it before naming anything Den-related or deciding where a file goes.
- **Upstream Den docs** own framework semantics (Entity / Aspect / Policy / Quirk). Use Den's model directly; a parallel local model is a defect.
- **`docs/`** holds research. A claim from it is authoritative only once verified against live `modules/` and evaluation.
- Upstream docs, READMEs and man pages describe upstream HEAD. The machine runs the revision in `flake.lock`; where the two disagree the pinned revision wins, and its own `--version` and schema output is the lookup.

## Hard Stop: Nix Store

`/nix/store/**` is off-limits: never read, list, grep, open, search, evaluate or
inspect it, including flake input materializations like `/nix/store/...-source`.
A store read by proxy is the same read — an eval or a build whose purpose is to
reveal what a store path contains is inspecting it.

Answer those questions from the two routes that stand in for it:

- **Packages, NixOS and Home Manager options**: `nh search packages <q>`, or `nh search options [--scope=nixpkgs|home-manager|all] <q>` (search.nixos.org).
- **A pinned input's contents**: `https://raw.githubusercontent.com/<owner>/<repo>/<rev>/<path>`, with `<rev>` from `flake.lock`. The URL names the revision it answers for; a store path carries only a content hash.

`rg` therefore always carries `--glob '!/nix/store/**'` and never roots at
`/nix/store`.

A task that needs the store itself: stop, say the repo forbids it, wait for the
user. A store query that already happened makes the session invalid — interrupt.

## Commands

Prefer **`just`** over raw `nix` / `nh` / `nixos-rebuild` when a recipe exists
(`just help`).

Nothing gates a commit — there is no devshell, so no git hook installs itself.
`just fmt` writes the formatting fixes `just fmt-check` reports.

### The agent builds; the user activates

Agent sessions have no tty. A command that prompts — for a password, a
confirmation, a pager, a selection — hangs or fails, and a failed *activation*
leaves the machine mid-switch.

- The agent's: `just os-build`, `nix build`, and `just build-vm <host>` when a host change carries risk. They catch the same errors without touching the live system.
- The user's: `just os-switch` (`nh os switch`, `nixos-rebuild switch`). It calls `sudo` and cannot authenticate here — hand it over and let them watch it and report back.
- The user's too: any other command that may prompt. Verification stays read-only, and a password prompt gets no workaround — `sudo -S` with a piped password, `--ask`, an askpass helper, `script`/`expect` all reach *activation* the back way.

A build is not routine verification. Run one only when the change is large (a
new aspect, a flake or package change, a host spec edit) or when the user asks
for it by name. A one-value edit — a keybind, a default, a string — is answered
by reading it and, at most, a `nix eval` of the option; a full `os-build` on it
spends minutes to restate what the edit already says.

Build-green is not activation-clean: Home Manager refuses to clobber a real file
an imperative tool already wrote, and that surfaces only during *activation* — the
step the agent cannot run. When a change takes effect only there, say so and
stop. An interrupt ends the turn where it ended: report that state, not a reason
for it.

### A long build leaves the foreground

A build outlasts a turn: `just os-build`, `nix build`, `nix flake check`, and a
from-source package build run for minutes or hours, and the conversation should
not sit waiting on one. This decides *where* a build runs, never *whether* one
should — "a build is not routine verification" still comes first.

Inside Paseo — `PASEO_AGENT_ID` is set in the shell — hand it to a subagent:
`create_agent` in this workspace with `notifyOnFinish`, told to run the build,
read any failure to its first cause, and report back. The subagent's tab holds
the log; this conversation stays free to read, edit or answer, and the outcome
arrives as a notification. Wait for that notification rather than polling.

Outside Paseo, the same command goes to the shell tool's background mode and
re-enters the turn when it exits.

One build at a time either way. They contend for the same nix daemon and eval
cache, so a second queues instead of overlapping — and none of this reaches the
live system: activation stays the user's step. The queue covers builds only; two
agents writing one checkout is a different failure, see **One writer per
checkout**.

## Editing Boundaries

Confirm before modifying: `flake.nix`, `flake.lock`, `pkgs/*`.
Direct OK: `modules/*`, `scripts/*`, `*.md`.

### Keep unrelated work out of the diff

The working tree usually holds the user's own in-flight edits, and sometimes
another agent's. Leave them alone, and leave them out of the report: a file
outside the requested scope gets no review, no comment, and no to-do treatment.

Scope every commit with explicit paths, never `git add -A` / `git add .`, so a
neighbouring uncommitted change cannot be swept in — but name the whole set when
the user asks for the working tree to be committed. Do not split a batch into
per-scope commits on your own: one commit for every changed file, with an
appropriate title and a body that records the detail.

Isolation is the user's call — the agent neither requires a worktree nor sends
the user off to create one. What it does not do is stay quiet while the tree
moves under it: a live second writer is a fact to report, never a process to
impose. `flake.lock` updates happen in the main checkout, or branches conflict.

### One writer per checkout

A checkout has one index and one `HEAD`. Two agents writing it interleave their
edits and their `git add` calls, and nothing in the tree records which edit is
whose. Herdr and Paseo cannot see each other's agents either, so the split is
declared rather than detected:

- **The user declares each surface.** A second Herdr workspace or pane, or a Paseo tab or workspace, on the same checkout is another writer until its first message says otherwise; read-only work is declared read-only.
- **A surface nobody declared is unknown, not empty.** Before writing, an agent reads what it can — `git status --porcelain`, `git worktree list`, and its own tool's peer list (`herdr agent list` in Herdr, `paseo list_agents --cwd` in Paseo). Each list covers its own tool and no other.
- **Unexplained changes belong to no one.** A file already modified at session start, or changed without this session writing it, is another writer's in-flight work: name the paths and stop. Do not revert it, do not carry it into a commit, and do not tidy it with `just fmt`.
- **`just fmt` writes the whole tree.** It counts as a write under these rules, and its output never joins a scoped commit.

A forgotten declaration is caught by the third rule, not by hope. Writes that
cannot be separated go one after the other; a separate checkout stays the user's
call.

Parallel work also decides what verification means: an eval is one fixed point
over the whole module tree, so branches that each evaluate clean prove nothing
about the merge. The merged tree is evaluated once, not once per branch.

## Placement (this repo)

Where a file goes is decided in exactly one place: **`CONTEXT.md` §Placement
Rules** — the shelf table, the mutable-shelf rule, and the single supported
desktop route. This section repeats none of it on purpose. Two copies of a
placement rule drift, and the stale one sends a file to a shelf nobody reads.

## Den Wiring

Entity = what exists (host/user), Aspect = behavior, Policy = topology,
Quirk/Pipe = structured data. Prefer class modules and `den.schema` over quirks,
pipes, or fleet patterns.

- **`includes`** is Den aspect composition, not Nix `imports`.
- A host aspect and a user aspect are one aspect model opened under different entity roots and contexts — `{ host }` versus `{ host, user }`.
- **Class** chooses the module system: host walk → `nixos`, user walk → `homeManager` (plus the rest of `user.classes`).
- **OS, privileged and machine-global** contributions go to host includes (or host glue); **home and user-session** contributions go to user includes.
- A mixed aspect (`nixos` + `homeManager` in one capability) belongs on the **host** when the OS half is needed; its HM half reaches the user through user includes or opt-in projection, never by assuming a merge.
- Prefer a host include plus user `host-aspects` over double-including the same mixed aspect on both sides.
- Classify by **scope, privilege, and which eval root must see it** — not by whether a fancy `services.*` option exists. Pure user tools often need only `homeManager` / `home.packages`.

### Silent failures

A clean evaluation never proves the change took effect.
Four ways a correct-looking edit contributes nothing while everything stays green:

- **An untracked `modules/**/*.nix` file.** `import-tree ./modules` walks git-tracked files only, so the file is absent rather than an error. `git add` it before any evaluation or flake-backed formatting.
- **An aspect with no include site.** Nothing `includes` it, so it is inert. Adding or renaming an aspect means moving the include site in the same commit.
- **A `den.schema.host.<fact>` written on the generated aspect.** It belongs on the entity, `den.hosts.<system>.<host>.<fact>`; on the aspect it is ignored and the consumer reads the default — an empty display set, for instance.
- **A battery assumed rather than enabled.** `den.batteries.host-aspects` is user opt-in only, not in `den.default` (`modules/users/loss.nix`); it projects `user.classes` from the current host's aspect tree. `({ user }: …)` on the host tree reaching users without it is an accident of the implementation, not an API.

For each, name the evidence — the include site, the tracking state, the node the
option sits on — rather than inferring from a green evaluation.

## Host Specs And Capabilities

A host spec declares **facts**; a capability aspect owns **behaviour**. Never
hard-bind one to the other.

- Machine facts — disk paths, mount points, device nodes, hardware quirks — stay out of `modules/**` capability aspects: not as defaults, not inside wrapper scripts, not in comments. The aspect knows its own contract (`~/Music`), never the machine.
- Host specs write values. An `if`, an activation, or glue for one named capability in a host file means the logic is in the wrong layer.
- Facts go on the entity as free-form host metadata: `den.hosts.<system>.<host>.<fact>`. `den.schema.host.<fact>` is a base module shared between all hosts, not one host's value.
- A capability reads facts through the injected `host` context and keeps a default of its own (`host.storage.music or null`). An absent fact means no wiring, not an error.
- Two checks before writing either side: remove the capability from the host's `includes` — does the host file still stand alone? Remove the host's fact — does the aspect still have a sane default?
- `writeShellScriptBin` wrapping a package to inject a machine path is a smell: the path belongs in another layer.

## Verification Order

Cheapest authoritative source first; source code last.

Research answers the question the current step asks — just in time, not just in
case. A question belonging to a later step, or to a branch the user has not
chosen, waits for that step or that choice.

1. **The module this repo owns.** Your own work is the first suspect, not the last
   resort: a module, derivation or host spec that just landed and now misbehaves is
   that change until the artifact proves it innocent — and the proof is cheap. For
   a packaged binary the first question is whether the installed file still hashes
   to what the derivation fetched; for anything else, whether the include site and
   the option node are the ones you think. The eta 0.3.0 outage was a missing
   `dontStrip` in `pkgs/by-name/eta`, and the search for it went through the
   runtime's byte layout instead.
2. **Docs and option metadata**: den docs, `nh search options` / `nh search packages`, upstream README and man pages. If these answer, stop here.
3. **The user**, for intent, preference, or a local fact they already hold. When the next step depends on a choice they own, get that choice before building a plan on top of it.
4. **An isolated probe**: `nix eval`, or a copy/scratch directory. A probe answers an unanswered factual question; it is not a debugging loop, and never the first resort for something documentation already states.
5. **Upstream source** (`*.go`, `*.vala`, Nix modules, a program's own implementation) only when nothing above answers.

Reading source is expensive and easy to misread: a mechanism found in code is a guess about the machine until the machine confirms it. Before opening a file, name the doc or probe that failed to answer and the question the source is meant to settle. If settling it still needs a live test, run the test instead — a dig that ends in "most likely" has answered nothing.

Never run a build-time-interpolated script inside the real home directory:
`HOME=…` does not isolate a path Nix expanded at build time, and running it *is* a
change to the user's machine. Evaluate with a substituted `homeDirectory`, or
work in a copy.

## Secrets

Credentials go through **sops-nix** (`lossilk.security._.sops`, age-encrypted
against the SSH host key): encrypted files are fine in the repo, plaintext is
not. A value that cannot be encrypted lives outside the repo and arrives as a
`path:` input, which `flake.lock` pins — so a content change needs a lock update
(`just up <name>`), and consumers name the input explicitly
(`{ nixosSecrets, ... }`: the `...` binds nothing).

## Pitfalls

A `/nix/store` path that an imperative tool wrote into a dotfile (the `gh`
credential helper in `~/.gitconfig` is the usual case) dies at the next
`nix store gc`: point those files at the bare command name, or at
`/run/current-system/sw/bin/`. A file Nix regenerates each activation carries its
store paths safely.
