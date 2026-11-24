# NixOS Configuration Agent Guide

Personal NixOS + Home Manager config on **denful/den** + **flake-parts**.
Local namespace: **`lossilk`** (`modules/den/default.nix`).

- **`CONTEXT.md`** is the terminology and placement glossary — read it before naming anything Den-related or deciding where a file goes.
- **Upstream Den docs** own framework semantics (Entity / Aspect / Policy / Quirk). Use Den's model directly; a parallel local model is a defect.
- **`docs/`** holds research. A claim from it is authoritative only once verified against live `modules/` and evaluation.
- Upstream docs, READMEs and man pages describe upstream HEAD. The machine runs the revision in `flake.lock`; where the two disagree the pinned revision wins, and its own `--version` and schema output is the lookup.

## Hard Stop: The Store Is Not A Source

Nothing is read out of `/nix/store/**` to answer a question: not listed,
grepped, opened or searched, and not its materialized flake inputs either
(`/nix/store/...-source`). A read by proxy is the same read — an eval or a build
run *in order to see what a store path contains* is inspecting it.

What that has never meant is that `nix` may not touch the store. A build writes
there, `just verify-store` checks it, `just store-clean` collects it, and
`just closure` / `just path` print paths out of it. Those are sanctioned: they
treat the store as a system, and none of them hands you its contents as an
answer. The question is what a command is *for*, not whether it mentions the
store.

One read is carved out, and only where it applies: §Verification Order names the
single boundary under which a **tool's own** source may be opened to settle how
that tool behaves. A flake input's source is not that tool. The boundary is
written there once, and nothing here restates it.

Three questions the ban is aimed at, and where each is answered instead:

| Question | Answer it from |
|---|---|
| Is this package or option there, and what is its default? | `nh search packages <q>`, `nh search options [--scope=nixpkgs\|home-manager\|all] <q>` |
| What does a pinned input actually contain? | `https://raw.githubusercontent.com/<owner>/<repo>/<rev>/<path>`, `<rev>` from `flake.lock` — the URL names the revision it answers for, a store path carries only a content hash |
| Did the build deliver what the derivation meant? | The artifact's own output: `nix log`, `nix build --rebuild`, the file's `--version` and `--help`. That is build output, not documentation |

`rg` still carries `--glob '!/nix/store/**'` and still never roots at
`/nix/store`: the glob costs nothing, and it catches a path that widens by
accident.

A task whose answer *is* the contents of a store path: stop, say the repo forbids
it, wait for the user. Evidence that came out of a store read is unusable — name
which evidence, re-derive it another way, and do not carry the conclusion
forward quietly.

## Where Things Live

| Path | Owns |
|---|---|
| `AGENTS.md` | the invariants that hold for every task here — this file |
| `CONTEXT.md` | placement and terminology: the only owner of where a file goes |
| `.agents/skills/<name>/SKILL.md` | procedures. Load the matching one before improvising |
| `docs/` | research, kept but not authoritative until it survives an eval |
| `modules/` | aspects; `modules/flake-parts/` wires the flake, `modules/den/` holds the namespace |
| `pkgs/by-name/<name>/` | repo-local packages, all of them |
| `scripts/` | bodies `just` calls; nothing else invokes them |

Three conventions follow from that table:

- **Each fact has one home.** A second copy of a rule is the defect — say so and
  fix the copy, never reconcile two copies by hand.
- **A procedure is a file, not a paragraph.** How-to belongs in a skill that can
  be loaded; this file keeps only what holds regardless of procedure.
- `.claude/skills/` is a mirror of `.agents/skills/` and is gitignored. Edit
  `.agents/skills/`; the mirror is derived and may be stale.
- `.agents/skills/` holds this repo's procedures; `~/.agents/skills/` holds the
  ones that hold everywhere. Working next to another agent is `agent-collab` —
  read it before your first edit; it is not repeated here.

## Procedures

| Skill | Load it when |
|---|---|
| `add-aspect` | creating a `modules/**/*.nix` aspect, wiring one into an include list, or adding a package-backed capability |
| `local-pkging` | packaging under `pkgs/by-name/`, repackaging an upstream binary, fixing one that fails at runtime, bumping one to a new release |
| `nix-eval-recursion` | `infinite recursion encountered`, or an overlay in the `final`-derived form has to be written or reviewed |
| `gtk-webview-nixos-fix` | a GTK/WebKitGTK app launches but renders small or blank, aborts on a dialog, or ignores scaling |
| `write-usable-copy` | writing or reviewing prose a human reads — comments, `*.md`, script messages, replies |

A skill owns the *how*; this file owns what must hold either way. Where a skill
restates a rule from this file, this file wins — and that restatement is the next
defect to fix.

A break inside den's own machinery — a handler, a classifier, the step that emits
one class and not another — is den's repository, not this one. Den arrives as a
pinned input whose CI and tests live upstream; read its debugging docs at the
revision `flake.lock` names.

## Commands

Prefer **`just`** over raw `nix` / `nh` / `nixos-rebuild` when a recipe exists
(`just help`).

Nothing gates a commit — there is no devshell, so no git hook installs itself.
`just fmt` writes the formatting fixes `just fmt-check` reports.

The recipes that come up most:

| Recipe | Does |
|---|---|
| `just fmt [paths]` | treefmt in write mode. Whole tree when given no path |
| `just fmt-check` | the same formatters, read-only, non-zero on any difference |
| `just lint [paths]` | static lint only: deadnix, statix, shellcheck, ruff-check |
| `just check` / `just check-all` | `nix flake check`; `check-all` adds `fmt-check`. The full gate — on request, not after every edit |
| `just os-build [args]` | `nh os build`: the whole system, without touching it |
| `just build-vm <host>` | a bootable VM image under `/tmp/result-<host>/`, for a change with host risk |
| `just diff <host>` | builds the new toplevel and diffs it against the running one — what activation would change |

`just help` lists the rest, and the justfile owns what each one does.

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

A build outlasts a turn, and the conversation should not sit waiting on one:
`just os-build`, `nix build`, `nix flake check`, and a from-source package build
run for minutes or hours. This decides *where* a build runs, never *whether* one
should — "a build is not routine verification" still comes first.

How a build is handed off depends on the harness, so the mechanisms live in
`docs/agent-harnesses.md` — Paseo's `create_agent`, eta's unawaited shell call,
and what each one's peer list covers. A harness not listed there is unknown, not
exempt; say which one you used.

One build at a time either way. They contend for the same nix daemon and eval
cache, so a second queues instead of overlapping — and none of this reaches the
live system: activation stays the user's step. The queue covers builds only; two
agents writing one checkout is a different failure, see **Concurrent work**.

## Editing Boundaries

Confirm before modifying: `flake.lock`, `pkgs/*`.
Direct OK: `modules/*`, `scripts/*`, `*.md`.

`flake.nix` is neither: it is generated from `flake-file.inputs` in
`modules/flake-parts/flake-file.nix`, and its first two lines say DO-NOT-EDIT.
Regenerating it, when that has to happen, and what a missed regeneration looks
like is `docs/flake-file.md`.

### Never push

The remote is the user's. `main` sits ahead of `origin/main` on purpose and that
gap is not a problem to fix. No `git push`, no remote ref change, no rebase,
amend or force on anything already published, no tag. A commit is where an
agent's work stops; publishing is the user's step.

### Commit shape

Subject `type(scope): what changed`, with `scope` the module, package or area
touched — `fix(eta):`, `chore(noctalia):`, `docs(placement):`. The body carries
the detail: what the change is, why the alternative was rejected, and a
`Verified:` line naming the command that actually ran and what it showed. A
`Verified:` line for something that never ran is a lie in the log.

### Concurrent work

A checkout has one index and one `HEAD`, and a merged tree evaluates as one fixed
point over the whole module tree: branches that each evaluate clean prove nothing
about the merge. So the split is structural rather than a matter of care —
**each track gets its own `git worktree`, and the main checkout belongs to the
merge owner alone.** A track with no worktree works serially; serial is the
fallback, not the rule. The merged tree is evaluated once, by the merge owner,
not once per branch. `flake.lock` updates happen in the main checkout, or
branches conflict.

Two harnesses running on one checkout cannot see each other's agents, so a
surface is declared rather than detected. The rules for that — a file you did not
change, commit scope, what a check may cost — are `agent-collab`
(`~/.agents/skills/agent-collab/SKILL.md`). That is agent conduct, not a fact
about this repo, so it is not repeated here.

What does stay a fact of this repo: `docs/agent-harnesses.md` has the per-harness
commands for listing peers, and `repo-conduct`
(`.agents/skills/repo-conduct/SKILL.md`) has the conduct this repo's own layout
decides — the whole-tree formatter, aspect names living inside files, and what a
lock update costs across hosts.

## Placement (this repo)

Where a file goes is decided in exactly one place: **`CONTEXT.md` §Placement
Rules** — the shelf table, the mutable-shelf rule, and the single supported
desktop route. This section repeats none of it on purpose. Two copies of a
placement rule drift, and the stale one sends a file to a shelf nobody reads.

## Den Wiring

Entity = what exists (host/user), Aspect = behavior, Policy = topology,
Quirk/Pipe = structured data. Prefer class modules and `den.schema` over quirks,
pipes, or fleet patterns.

`add-aspect` owns the procedure for creating and wiring an aspect. What follows
holds regardless of which procedure reaches it.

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

Two orders run a diagnosis, and they are not the same list.

**Suspicion** — what to doubt first: your own change, then anything this session
wrote, then the environment. Something that just landed and now misbehaves is
that change until the artifact proves it innocent. The eta 0.3.0 outage was a
missing `dontStrip` in `pkgs/by-name/eta`, and the search for it went through
the runtime's byte layout instead.

**Authority** — which source settles the question. Research is just in time: a
question belonging to a later step, or to a branch the user has not chosen,
waits for that step or that choice.

0. **The thing itself**, before any source about it: the error text verbatim, and
   the artifact's own account of itself — `--version`, `--help`, `nix log`, the
   difference a `--rebuild` shows. It costs nothing, it cannot be out of date, and
   it defines the question: a report about a missing file names the build it came
   from, and that build is what `--version` answers in one word. Reading a
   derivation's inputs to learn which revision is running is answering by
   archaeology a question the program will simply tell you.

1. **The module this repo owns**, read before anything upstream is opened: the
   include site that reaches this host, the option node the change sits on, the
   derivation phases that touch the file the build delivers. It is in the repo,
   so the first suspect is also the cheapest source.
2. **The implementation itself**, read before anything is run: a Nix module, a
   `*.go` / `*.vala` file, and — for a packaged tool — the tool's own source as
   it sits in the store. `nix-update` is a Python program under
   `/nix/store/*-nix-update-*/`, and what `--version=skip` does is forty lines
   of it. Reading costs nothing and answers exactly; a probe is a guess you paid
   for.

   This is the exception §Hard Stop points at, and its width is exactly this: the
   read settles how **the tool behaves when this repo invokes it**. Two questions
   sit outside it:

   - **"It starts, but something is missing at runtime."** That is a question
     about the artifact, so step 0 answers it. And when step 0 shows the running
     build is not the build you are reading, the revision question ends there
     instead of becoming a hunt through build inputs.
   - **A flake input.** An input is upstream code this repo consumes at a
     revision `flake.lock` pins, so it is read from upstream at that revision
     (its repository, its release notes, its test suite), never out of the store
     copy. The test: settling "how does `nix-update` treat an asset name" needs
     `nix-update`; settling "how does import-tree walk a directory" is an input's
     question, and den, import-tree and nixpkgs are answered from upstream.

   Using the store to learn a thing's provenance — which derivation produced it,
   what it was built from — is not this exception: its purpose is to describe the
   artifact, and step 0 lets the artifact describe itself. Printing a path the
   store already names (`just path`, `just closure`) stays sanctioned; walking
   back from a path to its build inputs is the archaeology step 0 replaces.

3. **Docs and option metadata**: den docs, `nh search options` /
   `nh search packages`, upstream README and man pages.
4. **The user**, for intent, preference, or a local fact they already hold. When
   the next step depends on a choice they own, get that choice before building a
   plan on top of it.
5. **A narrow eval**, when a fact cannot be read but can be computed: one
   attribute, `--raw` or a `-f` path into it, the smallest question that settles
   it. Nix evaluates a great deal in ordinary use and that is not a defect; the
   defect is evaluating the whole flake to re-confirm that nothing broke.

**Cost decides the method.** The cheapest step that settles it wins, and the list
above is that ladder: what the thing says about itself, then one line of source,
then one `grep`, then one sentence of documentation — running something comes
after all four. Downloading gigabytes, decompiling a binary, following a store
path to its derivation, or evaluating every host to settle a few-line question is
not diligence — it is the failure this section exists to prevent. None of these
run without the user's explicit approval, quoted in advance with the traffic and
the time it will take:

- `nix-update` (including `--version=skip`), `nix-build` on the system, any
  `nix-prefetch-*`;
- downloading a release asset to measure its size or its speed;
- decompiling or disassembling a binary;
- `nix eval --apply builtins.attrNames` over `nixosConfigurations` or
  `packages`: the whole flake, minutes of CPU, to print a list the tree already
  shows.

**One answer ends it.** The first evidence that settles the question stops the
investigation: before taking a further step, say what more that step would answer
— if you cannot, you are done. Digging past the answer does not cost time, it
costs the question, because a report about a missing file will feed a day of
source archaeology while `--version` closes it in one line.

**A hypothesis is not the question.** The error text, your own guess and a root
cause someone handed you are all suspects; the question is that the wanted
behaviour does not happen. When a suspect falls, go back to the question rather
than testing the next suspect.


Verification is narrow and once per turn: `git diff`, `grep`, `nixfmt --check`,
`bash -n`, one attribute read back. A dig that ends in "most likely" has answered
nothing — but the answer to that is to read the next file, not to run the
machine.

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

## When This File Is Wrong Or Silent

The user outranks this file: an instruction they give in the session is the one
that applies, and a rule here that contradicts it is stale, not binding. Say
which rule is being set aside and why — never quietly obey neither.

Below that, each file wins on what it owns: this one on invariants, `CONTEXT.md`
on placement and terminology, a skill on its procedure, `docs/` on nothing until
it survives an eval. Two of them disagreeing is a defect in the copy, and naming
it is part of the task.

A case this file does not cover is not a licence to invent a policy: do the
smallest reversible thing the nearest written rule implies, and report the gap
so it can be written down.

## Pitfalls

A `/nix/store` path that an imperative tool wrote into a dotfile (the `gh`
credential helper in `~/.gitconfig` is the usual case) dies at the next
`nix store gc`: point those files at the bare command name, or at
`/run/current-system/sw/bin/`. A file Nix regenerates each activation carries its
store paths safely.
