# AGENTS.md

NixOS + Home Manager config on `denful/den` + `flake-parts` (namespace `lossilk`).

- **Confirm first**: `flake.lock`, `pkgs/*`. Never edit `flake.nix` directly (`flake-file.inputs` + `just write-flake`).
- **Never run**: `just os-switch`, `sudo`, `git push`, `jj git push`, or repo-wide `jj op restore` (unless asked; `op log` is shared across all workspaces and auto-exports to `.git`).
- **Den**: Put `nixos` and mixed (`nixos` + `homeManager`/`user`) aspects on the host; put host facts on `den.hosts.<system>.<host>` (not `den.aspects`), read via `{ host, ... }: host.<fact> or null`.
- **Track before eval**: Snapshot/stage new `.nix` / `source.json` files (`jj --no-pager status` when `.jj/` exists, else `git add <paths>`) before Nix commands.
- **VCS (`jj` preferred)**:
  - When `.jj/` exists: use `jj --no-pager` with `-m`/`--stdin` (never interactive commands like `jjui`, `split`, `diffedit`, `arrange`). Keep one logical change per unit via `jj commit -m ...` (or `jj commit <paths> -m ...` to split by path); fold follow-ups with `jj squash -u` / `jj absorb`. Use `jj workspace add` (+ `jj workspace forget` on cleanup) for parallel agents so the `default` workspace stays with the user and shared `.git` avoids concurrent external writers (every `jj` command triggers `auto git import`/`export`).
  - Megamerge (`modules/dev/git/jujutsu.nix`, `.agents/skills/jj-megamerge/SKILL.md`): enables single-eval whole-system NixOS testing across parallel tracks without repeating costly per-branch closure builds or missing cross-module option conflicts. Never modify `private:*` commits or run `jj tug` / move bookmarks unless asked. Start independent work via `jj new trunk()`, or after committing above a megamerge run `jj stage` to slide independent changes between `trunk()` and `closest_merge(@)` (`jj stack <rev>` attaches an existing change).
  - Plain `.git/` (including `git worktree` without `.jj/`): do not run `jj`; use `git add <paths>` + `git commit -F - <<'EOF'`.
  - Commit message: English `type(scope): summary` + `Verified:` + `Assisted-by: <model>`.
- **Verify cheaply**: Run `just fmt <files>`, `just lint <files>`, `just verify-fast`, `just verify-den`, `just verify-host <host>` on individual tracks; skip heavy `just check` / `just os-build` / `just build-vm` unless asked (reserved for unified megamerge testing). Avoid `/nix/store/**` as docs (`nh search` instead).
- **Language**: Repo text in English; replies to user in Chinese.
