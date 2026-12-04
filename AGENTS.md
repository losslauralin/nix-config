# AGENTS.md

NixOS + Home Manager config on `denful/den` + `flake-parts` (namespace `lossilk`).

- **Confirm first**: `flake.lock`, `pkgs/*`. Never edit `flake.nix` directly (`flake-file.inputs` + `just write-flake`).
- **Never run**: `just os-switch`, `sudo`, `git push`, or `jj git push`.
- **Den**: Put `nixos` and mixed (`nixos` + `homeManager`/`user`) aspects on the host; put host facts on `den.hosts.<system>.<host>` (not `den.aspects`), read via `{ host, ... }: host.<fact> or null`.
- **Track before eval**: Stage/snapshot new `.nix` / `source.json` files (`jj --no-pager status` when `.jj/` exists, else `git add <paths>`) before Nix commands.
- **VCS (`jj` preferred)**: Use `jj --no-pager` with `-m`/`--stdin` (never interactive TUI/editor commands); `jj workspace add` for parallel tracks. Plain `.git/`: `git add <paths>` + `git commit -F - <<'EOF'`. English `type(scope): summary` + `Verified:` + `Assisted-by: <model>`.
- **Verify cheaply**: `just fmt <files>`, `just lint <files>`, `just verify-fast`, `just verify-den`, `just verify-host <host>`. Avoid `/nix/store/**` as docs (`nh search` instead).
- **Language**: Repo text in English; replies to user in Chinese.
