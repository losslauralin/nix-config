---
name: jj-megamerge
description: Use Jujutsu megamerge workflows in nix-config to combine parallel tracks and agent workspaces into a single NixOS evaluation/build pass while keeping each feature independent for landing.
---

# Jujutsu Megamerge Workflow for `nix-config`

Use a persistent local `private: megamerge` merge commit (`M`) as an integration sandbox so multiple independent tracks evaluate and build together once, instead of repeating expensive NixOS flake evaluations per branch.

## Why Megamerge Fits `nix-config`

- **Single expensive evaluation**: Evaluating and building full NixOS closures (`just os-build`, `just check`, `just build-vm`) on every isolated branch multiplies flake eval and store churn. Testing on `M` checks all active changes in one closure.
- **Cross-module collision detection**: Independent branches can compile alone yet collide on shared NixOS/Home Manager options or aspect wiring when combined; `M` exposes those conflicts immediately.
- **Clean independent landing**: Underlying tracks stay decoupled above `trunk()`, so each feature lands cleanly via its own PR or incremental `main` advance without exposing `M` (`private:*` commits are blocked from `jj git push`).

## Repo Aliases (`modules/dev/git/jujutsu.nix`)

- `closest_merge(to)` (`heads(::to & merges())`): finds the nearest merge commit `M` in the ancestry of `to`.
- `jj stack <rev>`: rebases `<rev>` after `trunk()` and before `closest_merge(@)` so an existing track joins `M`.
- `jj stage`: runs `jj stack` on `closest_merge(@)+:: ~ empty()`, sliding committed work above `M` down between `trunk()` and `M`.
- `jj restack`: rebases all mutable roots above `trunk()` onto `trunk()` with `--simplify-parents`.
- `closest_pushable(to)`: finds the nearest mutable, non-empty, described ancestor that is not a `private:*` commit, mutable merge, or descendant of either.
- `revsets.bookmark-advance-to`: set to `closest_pushable(@)`, so `jj bookmark advance` / `jj tug` refuses to pull bookmarks onto or across `M` (resolves to multiple track heads and errors out).
- `jj tug`: shorthand for `jj bookmark advance` (uses `revsets.bookmark-advance-to`).
- `git.private-commits`: `description(glob:'private:*')` blocks pushing `M` to Git remotes.

## Core Operations (Non-Interactive)

### 1. Create or reuse the integration node `M`

Create `M` from two or more parallel tracks and keep an empty working copy `@` on top:

```bash
jj --no-pager new <revA> <revB> -m "private: megamerge"
jj --no-pager new
```

Keep the `"private: megamerge"` description so `M` persists as a reusable sandbox. If all tracks land and `M` drops to a single parent, `merges()` stops matching it until you re-attach two or more parents (for example, `jj --no-pager rebase -r M -d <revA> -d <revB>`).

### 2. Pull an external branch or workspace track into `M`

When parallel work finishes on a standalone branch or `jj workspace add` track:

```bash
jj --no-pager stack <rev>
```

### 3. Spin independent work written above `M` back down

Commit discrete units above `M` first so `@` stays empty on top, then run `jj stage`:

```bash
jj --no-pager commit -m "feat(scope): summary"
jj --no-pager stage
```

The new commit moves between `trunk()` and `M` as an independent branch while `@` keeps all merged changes on disk.

### 4. Fold integration fixes back into the owning track

Fix bugs discovered during combined NixOS testing on `@`, then fold them back without leaving `M` dirty:

- Automatic line-history attribution: `jj --no-pager absorb`
- Explicit target revision: `jj --no-pager squash --into <rev> -u`

### 5. Detach a track from `M` without deleting it

```bash
jj --no-pager rebase -r M -d 'parents(M) ~ <rev>'
```

`<rev>` remains intact outside `M` while `M` drops it from the combined tree.

### 6. Land finished tracks

- **PR workflow (all or partial merges)**: push each finished track's bookmark separately. After any subset merges on GitHub, run:

  ```bash
  jj --no-pager git fetch
  jj --no-pager restack
  ```

  `--simplify-parents` removes already-merged ancestors from `M`, and tracks whose diff is now in `trunk()` are automatically abandoned while remaining tracks stay rebased under `M`.
- **Direct-to-`main` incremental push** (user action, never by agent): point `main` to one finished track (`jj --no-pager bookmark set main -r <rev>`), push, then run `jj --no-pager restack`. Retire `M` when done with `jj --no-pager new main && jj --no-pager abandon M`.

## Verification Split

- **Per-track / agent edits**: run cheap checks only (`just fmt <files>`, `just lint <files>`, `just verify-fast`, `just verify-den`, `just verify-host <host>`).
- **Unified integration on `M`**: run expensive whole-system checks once (`just os-build .#<host>`, `just check`, `just build-vm <host>`, or `just os-switch` by user).

## Guardrails

- Never modify `private:*` commits directly unless explicitly asked.
- Do not run `jj tug` / `jj bookmark advance` from `M` or commits stacked above `M` (`closest_pushable(@)` guards against this by excluding `private:*` and mutable merge descendants, causing it to error on multiple track heads).
- Never run repo-wide `jj op restore` (or undo across another workspace's operations) unless explicitly asked: `op log` is shared across all workspaces and `auto git export` projects restored state into shared `.git` refs.
- Keep parallel agents in dedicated `jj workspace` directories rather than sharing the `default` workspace, and never run standalone `git` CLI commands against the colocated `.git` store.
- Snapshot new `.nix` or `source.json` files with `jj --no-pager status` before Nix commands (per `AGENTS.md`).
