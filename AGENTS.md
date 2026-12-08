# AGENTS.md

- Confirm before editing `flake.lock` or `pkgs/*`. Never edit `flake.nix` directly (use `flake-file.inputs` + `just write-flake`).
- Never run `just os-switch`, `sudo`, `jj git push`, `jj op restore`, or any `git` CLI command (`jj` only).
- **VCS (`jj` only)**: Use `jj --no-pager` non-interactively. Run `jj --no-pager st` after creating `.nix` or `source.json` files. Search full history with `jj --no-pager log -r 'description(substring-i:"...")'`, `-r 'files("...")'`, or `-r 'all()'` (bare `jj log` omits older `trunk()` commits); after committing, `@` is empty and the committed change is `@-`. Commit via `./scripts/jj-commit.sh <<'EOF'` (reads multiline English `type(scope): summary` + why + `Verified:` from stdin and auto-appends `Assisted-by:` from Paseo). Never modify `private:*` commits or move bookmarks unless asked. For parallel/megamerge tracks, see `.agents/skills/jj-megamerge/SKILL.md`.
- **Verify once, then stop**: `just verify-fast` for docs/scripts; `just verify` (`verify-fast` + `verify-den` + `verify-host`) plus `NO_NOM=1 nix build --no-link .#<pkg>` for NixOS/package edits; `just fmt <changed-files>` only on edited `.nix`/`.py`. Do not repeat overlapping checks, launch GUI apps against the live desktop session, or read `/nix/store/**` as docs (`nh search` instead).
- Repo text in English; replies to user in Chinese.
