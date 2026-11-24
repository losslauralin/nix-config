---
name: add-aspect
description: Add lossilk aspects in this Den Nix config. Use when creating a modules/**/*.nix aspect, wiring an existing aspect into a host/user include list, or adding a package-backed capability aspect.
---

# Add Aspect

Add or wire one Den aspect by copying the nearest local pattern. Keep the edit narrow.

## Branches

- **Wire existing aspect**: edit only the minimal include site.
- **Create aspect**: add or edit one aspect file plus the minimal include site.
- **Package-backed capability**: wire a package into an aspect; direct `pkgs/*` and `flake.lock` edits still require explicit confirmation as described in `AGENTS.md`. `flake.nix` is generated, so it is not an edit target — `docs/flake-file.md`.

## Steps

1. Read the local pattern.

   Read `AGENTS.md`, `CONTEXT.md`, the nearest existing aspect module, and the nearest include site.

   Completion: you can name the copied pattern, target aspect path, include style, and include site; no command has read, listed, grepped, opened, evaluated, or inspected `/nix/store/**`.

2. Choose the route.

   Decide which branch applies: wire existing, create aspect, or package-backed capability. Choose the target attrpath and file path from the nearest local namespace style, not memory.

   Completion: the planned attrpath, file path if any, include expression, and validation command are fixed before editing.

3. Verify package and option facts when needed.

   Use user-provided facts or `nh search`: `nh search packages <query>` for packages, and `nh search options [--scope=<SCOPE>] <query>` for NixOS/Home Manager options where scope is `nixpkgs`, `home-manager`, or `all`.

   Completion: either no package or option fact is needed, or every package/option claim came from the user or `nh search`; unresolved facts are turned into a user question instead of a guess.

4. Edit narrowly.

   Add or edit only the aspect and the minimal include site. Treat an aspect as an attrset of class modules. Use `includes` for Den aspect composition. Use angle-bracket includes only where the target include site already uses that style. Prefer ordinary class modules and `den.schema`; do not introduce quirks, pipes, or fleet patterns unless the user explicitly asked for that design.

   Completion: the diff contains no unrelated refactor, no preference-only movement, no invented namespace style, and no Den `includes` confused with Nix module `imports`.

5. Track new aspect files before evaluation.

   If a new `modules/**/*.nix` file was created, run `git add <file>` before any Nix evaluation, flake-backed formatting, or other import-tree-dependent command.

   Completion: `git status --short` shows each new `modules/**/*.nix` file as tracked (`A`), not untracked (`??`).

6. Format and validate.

   Use repo recipes (`verify-change`): `just fmt <changed-files>`, `just lint <changed-files>`, `just verify-fast`, `just verify-den`, and `just verify-host <host>` when the change touches a host, user, or desktop aspect. `just check` runs when the user asks for it.

   Completion: validation passed, or the exact failing command and failure are reported without using `/nix/store/**` as evidence.

## Parallel Work

When another track may be writing at the same time, what you have is a set of
paths, not a feature. `AGENTS.md` §Concurrent work owns the model: one `git
worktree` per track, the main checkout belonging to the merge owner, the merged
tree evaluated once by that owner.

- **An aspect and its include site are one change.** A branch that carries the
  file and not the line is a branch nothing has exercised (`AGENTS.md` §Silent
  failures). Do both when both paths are yours.
- **An include list you do not own is a registration point.** Another track may
  need a line in the same file; name the line you need and hand it over. Two
  worktrees editing it merge into a tree neither of them evaluated.
  `default.nix` include lists are the usual shared file.
- **Hand over a branch, not a checkout.** The merge owner merges and runs the
  evaluation; you do not merge into `main` yourself.

## Stop Rules

- If a task's answer would be the contents of a `/nix/store/**` path, stop and
  wait for user direction. §"The Store Is Not A Source" in `AGENTS.md` owns that
  rule; nothing here narrows or restates it.
- If evidence already came out of a store read, name it as unusable and
  re-derive it another way instead of building on it.
- If package or option lookup cannot be answered by `nh search` or the user, ask rather than guessing.
- If the work requires `flake.lock` or `pkgs/*`, get explicit confirmation before editing. A flake input is not one of those: it goes in `flake-file.inputs`, then `just write-flake`.
