---
name: verify-tiers
description: Tiered verification and low-overhead shipping workflow for this nix-config repository. Match check cost (zero-eval parse/guard vs Den graph vs host eval vs package/system build) to actual blast radius so trivial few-line edits finish in seconds without full NixOS evaluation or wasted scans.
---

# Tiered Verification for `nix-config`

Match verification depth to the actual blast radius of a change. Do not default to full NixOS evaluation or `just fmt` (which evaluates the flake) on trivial few-line edits.

## 1. Four Verification Tiers

Pick the **lowest** tier that covers the real risk. If the user explicitly asks to skip verification, skip it.

| Tier | Scope & Examples | Required Checks | Explicit Skip List | Target Time |
| --- | --- | --- | --- | --- |
| **Tier 0 (Trivial)** | Docs, skills, comments, deleting a dead option/env var/package line, removing a single `includes` entry, or obvious 1–5 line tweak | `just verify-fast` (~50ms) + `nix-instantiate --parse <file>` (~10ms, if `.nix` edited) | **Skip all flake eval**: no `just fmt`, no `just verify-den`, no `just verify-host`, no `nix build` | **< 5s** |
| **Tier S (Small)** | ≤ 3 files: adding/swapping a known nixpkgs package, small single-module option change, script edit, or `scripts/repo-guard.py` rule | `just verify-fast` + `nix-instantiate --parse <files>`; run `just verify-den` (~5–15s) **only** if Den wiring (`includes`/aspects/hosts/users) changed | Skip `just verify-host`, `nix build`, `just os-build`, `just check`; skip `just fmt` when formatting already matches surrounding code | **< 30s** |
| **Tier M (Medium)** | New or modified `pkgs/by-name/<pkg>`, new host/user aspect wiring, `den.schema.*` change, `flake-file.inputs` + `just write-flake`, or multi-file module refactor | `just fmt <changed-files>`, `just verify` (`verify-fast` + `verify-den` + `verify-host`), plus `NO_NOM=1 nix build --no-link .#<pkg>` when `pkgs/` changed | Skip `just os-build`, `just check`, `just build-vm` unless closure/boot behavior is in scope | **1–3 min** |
| **Tier L (Large)** | `flake.lock` / nixpkgs bump, kernel/boot/disko/systemd/NVIDIA/compositor plumbing, or multi-track megamerge integration | `just verify`, affected `NO_NOM=1 nix build --no-link .#<pkg>`, and `just os-build .#<host>` once on the integration tip | Never run `just os-switch` (user-only); never repeat overlapping checks | **Full build** |

## 2. Repo-Specific Cost Traps

- **`just fmt` triggers flake evaluation (~15–20s)**: `just fmt` wraps `nix fmt`. For Tier 0 / small obvious `.nix` edits where indentation already matches the file, do **not** burn 20 seconds on `just fmt` — run `nix-instantiate --parse <file>` (~10ms) to prove valid Nix syntax instead.
- **`just verify` runs full host evaluation (~30–90s)**: `just verify` chains `verify-fast` + `verify-den` + `verify-host`. Never run it on docs, comments, or trivial line deletions.
- **Zero-cost static guard first**: `just verify-fast` (`scripts/repo-guard.py`) runs in milliseconds with zero Nix evaluation and already catches untracked `.nix`/`source.json`, broken doc paths, `source.json` schema errors, redundant `_: {` wrappers, and forbidden env vars.
- **No speculative scanning**: Do not grep the whole repository, inspect `/nix/store/**`, or scan user runtime directories (e.g., `~/.local/share/...`) unless the task specifically investigates that runtime state. Check locked nixpkgs directly for package names and upstream releases/source for upstream questions.
- **Keep output short**: Pipe verbose build logs through `| tail -n 40` when only pass/fail or error lines are needed.

## 3. Coordinator & Task Dispatch Protocol

When creating or drafting a task (`draft_task` / `create_task`):

1. **Declare `Tier: 0 | S | M | L` and an explicit skip list** at the top of the task description (e.g., `Tier: 0 — run just verify-fast only; skip just fmt, verify-den, verify-host, and nix build`). Without an explicit skip list, executors over-verify by habit.
2. **Do not spawn a worktree task for a trivial Tier 0 edit** when the user explicitly asked for it in chat — edit, parse/guard-check in milliseconds, commit, and stop.
3. **Route by Tier**: Use fast execution for Tier 0 / S; reserve isolated worktrees and deeper models for Tier M / L or parallel multi-file tracks.

## 4. Pre-Handoff Cleanliness (`jj`)

Follow `jj-vcs` for Jujutsu mechanics and `AGENTS.md` for repo VCS boundaries:

- Always pass `--no-pager`; never run interactive `jj` commands or repo-wide `jj op restore`.
- Run `jj --no-pager st` after adding new `.nix` / `source.json` files (required before any Nix eval/build or `just verify-fast`).
- Commit via `./scripts/jj-commit.sh <<'EOF'` with an English `type(scope): summary` message.
- Verify `jj --no-pager show -r @- --stat` contains only intended files (no `.eta/` files, no stray logs).
