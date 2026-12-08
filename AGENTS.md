# AGENTS.md

- Confirm before editing `flake.lock` or `pkgs/*`. Never edit `flake.nix` directly (use `flake-file.inputs` + `just write-flake`).
- Never run `just os-switch`, `sudo`, `jj git push`, `jj op restore`, or any `git` CLI command (`jj` only).
- Use `jj --no-pager` non-interactively: run `jj --no-pager st` after creating `.nix` or `source.json` files, and commit with `jj --no-pager commit -m ...` (`type(scope): summary` + `Verified:` + `Assisted-by: <model>`). Never modify `private:*` commits or move bookmarks unless asked. For megamerge workflows, see `.agents/skills/jj-megamerge/SKILL.md`.
- Verify with `just verify-fast` (default) or `just verify` (`verify-fast` + `verify-den` + `verify-host`); use `just fmt`/`just lint` only when formatting/linting `.nix`/`.py`. Use `nh search` instead of reading `/nix/store/**`.
- Repo text in English; replies to user in Chinese.
