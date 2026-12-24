# AGENTS.md

- **Approvals & generated files**: Confirm before editing `flake.lock` or `pkgs/*`. Never edit `flake.nix` directly (use `flake-file.inputs` + `just write-flake`).
- **Forbidden commands**: Never run `just os-switch`, `sudo`, `jj git push`, `jj op restore`, or any `git` CLI command (`jj` only).
- **VCS (`jj` only)**: Keep every `jj` command non-interactive (`--no-pager` plus `-m`/`-u` or `JJ_EDITOR=true`). Commit via `./scripts/jj-commit.sh <<'EOF'` with an English `type(scope): summary` message. Do not modify `private:*` commits or move bookmarks unless asked.
- **Verify once, then stop**: `just verify-fast` for docs/scripts; `just verify` (`verify-fast` + `verify-den` + `verify-host`) plus `NO_NOM=1 nix build --no-link .#<pkg>` for NixOS/package edits; `just fmt <changed-files>` only on edited `.nix`/`.py`. Do not launch live GUI apps or read `/nix/store/**` as docs (`nh search` instead).
- **Language**: Repo text in English; replies to user in Chinese.
- **Repo skills**: Read `.agents/skills/den-nix-config/SKILL.md` before editing `modules/` or `pkgs/`. Read `.agents/skills/gtk-wayland-nvidia/SKILL.md` for Wayland/NVIDIA display or WebKitGTK issues.
