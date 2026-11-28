---
name: verify-change
description: "Pick and run the cheapest verification gate that actually proves a change in this nix-config, and produce an accurate Verified: line for the commit body. Use before committing any edit to modules/, pkgs/, scripts/, justfile, or flake-file.inputs."
---

# Verify Change

Match the verification gate to the files changed. Run only what answers the question; do not run `just check` or `just os-build` as routine checks.

## Gate Routing

| Changed path | Run | What it proves |
|---|---|---|
| Any `.nix` / `.sh` / `.py` / `justfile` | `just fmt <files>` then `just lint <files>` | Formatting and static lint (`deadnix`, `statix`, `shellcheck`, `ruff-check`) |
| Any repo edit | `just verify-fast` | ~30 ms: tracked `.nix` / `source.json`, `source.json` schema, non-empty hashes, hicolor icons, forbidden patterns |
| `modules/**` (aspects, schemas, flake-parts, hosts, users) | `just verify-den` | ~2–3 s: `den #694` user-scope `nixos`, no double-included mixed aspects, no entity keys on `den.aspects`, host registration, `overlays.default` recursion & `local` keys |
| `modules/desktop/**`, `modules/hosts/**`, `modules/users/**`, or any module with `assertions` | `just verify-host <host>` | ~4–7 s: evaluates every native NixOS + Home Manager `assertions` (including Umbriel `spawn` targets and portal wiring) |
| Any `flake-file.*` option | `just write-flake` then `nix build --no-link .#checks.x86_64-linux.check-flake-file` | `flake.nix` matches `modules/` declarations |
| `pkgs/by-name/<name>/**` or `pkgs/lib/**` | `just verify-fast` + `NO_NOM=1 just nb .#<name>` | Derivation builds and passes `installCheckPhase` (quote first if upstream tarball download is needed) |
| Narrow option/value edit | One `nix eval --raw` / `--json` on the exact target attribute | Proves the live evaluated config actually picked up the change |
| Large host-risk change or user request | `just check` / `just os-build` / `just build-vm <host>` | Full flake check or system build (leave foreground for long builds; `docs/agent-harnesses.md`) |

## Reporting (`Verified:`)

Every commit body ends with a `Verified:` line listing only commands that actually ran and their observed output.

- Separate what was **built** from what was only **evaluated** or **syntax-checked**.
- If a check did not run (for example, an uncached upstream download or `just os-switch` activation), state that explicitly rather than omitting it.

## Stop Rules

- Never run `just os-switch` or any command that prompts for a password or tty. Activation belongs to the user.
- Never inspect `/nix/store/**` as documentation; use the artifact's own `--version`/`--help`, repo source, or narrow `nix eval`.
- When `just verify-fast` fails on an untracked `.nix` file, `git add` it before re-evaluating — `import-tree` and `pkgs-by-name` ignore untracked files.
