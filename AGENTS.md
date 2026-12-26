# AGENTS.md

- **Approvals & generated files**: Confirm before editing `flake.lock` or `pkgs/*`. Never edit `flake.nix` directly (use `flake-file.inputs` + `just write-flake`).
- **Forbidden commands**: Never run `just os-switch`, `sudo`, `jj git push`, `jj op restore`, or any `git` CLI command (`jj` only).
- **VCS (`jj` only)**: Keep every `jj` command non-interactive (`--no-pager` plus `-m`/`-u` or `JJ_EDITOR=true`). Commit via `./scripts/jj-commit.sh <<'EOF'` with an English `type(scope): summary` message. Do not modify `private:*` commits or move bookmarks unless asked.
- **Tiered verify (verify once, then stop)**: Match check depth to blast radius per `.agents/skills/verify-tiers/SKILL.md` — **Tier 0** (docs/comments/trivial few-line edits): `just verify-fast` (+ `nix-instantiate --parse` for `.nix`), skip `just fmt` and all Nix flake eval; **Tier S**: `just verify-fast` (+ `just verify-den` only if Den wiring changed); **Tier M/L**: `just fmt <changed-files>` + `just verify` (+ `NO_NOM=1 nix build --no-link .#<pkg>` for `pkgs/`). Do not launch live GUI apps or read `/nix/store/**` as docs (`nh search` instead).
- **Language**: Repo text in English; replies to user in Chinese.
- **Repo skills**: Read `.agents/skills/verify-tiers/SKILL.md` to size verification and avoid over-testing; read `.agents/skills/den-nix-config/SKILL.md` before editing `modules/` or `pkgs/`; read `.agents/skills/gtk-wayland-nvidia/SKILL.md` for Wayland/NVIDIA display or WebKitGTK issues.
