---
name: den-nix-config
description: Den framework model, three-layer function parameter rules, local package conventions, and repo-specific boundaries for this nix-config repository. Read before creating or editing files under modules/ or pkgs/, adding packages, declaring flake inputs, or debugging Den aspect wiring.
---

# Den & `nix-config` Conventions

Reference for the `denful/den` architecture used in this repository (`modules/den/default.nix`, `modules/flake-parts/`, and `https://den.denful.dev/overview/`).

## Core Den Model

- **Entities (`den.hosts`, `den.schema`)**: Typed records describing what exists (hosts, users). Host schemas live in `modules/den/schema/host/displays.nix` and `modules/den/schema/host/gpu.nix`; `modules/den/default.nix` sets `den.schema.user.classes = lib.mkDefault ["user" "homeManager"]`. Every declared host must correspond to `modules/hosts/<host>/default.nix`.
- **Aspects (`den.aspects`, `lossilk.*`)**: Feature-oriented configuration bundles spanning multiple module classes. Aspects can declare `includes`, nested sub-aspects, and class outputs.
- **Classes (`nixos`, `homeManager`, `darwin`, `user`)**: Target module systems where aspect config lands (`user` routes to `users.users.<name>`).
- **Context (`host`, `user`, `home`)**: Runtime entity bindings passed into parametric aspects so features run only where the required context exists (prefer context over `mkIf` toggles).
- **Batteries (`den.batteries.*`)**: Built-in reusable aspect factories. `den.default` in `modules/den/default.nix` enables `den.batteries.define-user` and `den.batteries.hostname` globally (plus `allowUnfree = true`, `config.flake.overlays.default`, `stateVersion = "26.05"`, and Home Manager global/user package defaults).
- **Namespace (`inputs.den.namespace "lossilk" true`)**: Defined in `modules/den/default.nix`, exposing aspects under `lossilk.*` (and `<lossilk/...>` angle-bracket lookups when `__findFile` is in scope). The `_` segment in aspect paths (e.g., `lossilk.desktop._.apps._.pulse`) is Den's alias for `provides` sub-aspects.

## Three-Layer Function Parameter Rules

Traditional NixOS/flake habits conflict with Den reflection and `_` naming. Apply the exact rule for each layer:

| Layer | Rule | Do | Avoid |
| --- | --- | --- | --- |
| **1. Top-level file** (flake-parts module via `import-tree`) | Add `{ ... }:` only when referencing `inputs`, `lib`, `den`, `lossilk`, `config`, or `__findFile`. Otherwise emit a bare attrset `{ ... }`. | `{ lossilk, ... }: { ... }` or `{ lossilk.foo = ...; }` | `_: { ... }` (collides visually with Den's `_` `provides` alias) |
| **2. Aspect layer** (Den parametric aspect) | Write a function only when consuming entity context (e.g., `{ host, ... }:`, `{ host, user, ... }:`). Den inspects `builtins.functionArgs` to decide when to invoke it. Otherwise write a plain attrset. | `lossilk.gaming._.min = { host, ... }: { ... };` or `lossilk.foo = { ... };` | `= _: { ... }` |
| **3. Class inner layer** (`nixos` / `homeManager` / `darwin`) | Write `{ pkgs, ... }:` / `{ config, lib, pkgs, ... }:` only when referencing module args; otherwise write a plain attrset. | `homeManager = { pkgs, ... }: { home.packages = [ pkgs.logseq ]; };` | Unused arg lists |

- **Dot-through vs block syntax**: Single-class aspects may use dot-through (`lossilk.desktop._.apps._.pulse.homeManager = ...;`) or block form (`lossilk.desktop._.apps._.logseq = { homeManager = ...; };`). Always use block form when declaring multiple classes or `includes`.
- **Angle-bracket lookups**: `<lossilk/path/to/aspect>` requires `__findFile` in lexical scope (e.g., `modules/users/loss.nix`). `deadnix` is configured with `no-underscore=true` so it keeps `__findFile`.
- **Ignored files**: `import-tree` skips filenames starting with `_` (e.g., `modules/hosts/mechrevo-nixos-noctalia/_disko.nix`, `modules/nix/_substituters.nix`); import them explicitly.

## Fastest Paths for Common Tasks

### Add a nixpkgs package to a host

1. Verify the locked nixpkgs attribute directly (use `nh search` or targeted `nix eval`—do not scan the whole repository).
2. Add or edit a focused aspect under `modules/` (e.g., `modules/desktop/apps/logseq.nix`) and include it in the target host (`modules/hosts/<host>/default.nix`) or user (`modules/users/loss.nix`) according to the class boundary below.
3. Immediately run `jj --no-pager st` after creating `.nix` or `source.json` files so `import-tree` / `pkgs-by-name` / flake evaluation sees them.

### Local packages (`pkgs/by-name/*`)

- **Always consume via `pkgs.local.<name>`**: `flake.overlays.default` (`modules/flake-parts/nixpkgs.nix`) nests only `pkgs/by-name/*` under `pkgs.local` so local packages never shadow upstream nixpkgs attributes (e.g., `pkgs.local.pulse`, never `pkgs.pulse`). Keep `{ local = withSystem ...; }` as a literal attrset to avoid overlay infinite recursion.
- **Prebuilt GitHub Releases**: Place metadata in sibling `source.json` and fetch with `pkgs/lib/fetchGitHubRelease.nix` (URL-encodes `+` and spaces). Do not inline release download URLs.
- **MyGo desktop apps**: Use `pkgs/lib/mkMyGoApp.nix` (`gtkVersion = 3` default, or `4`). It wraps bare-soname dlopen libs via `lib.getLib` into `LD_LIBRARY_PATH`, runs `patchelf --set-interpreter` *after* `wrapProgram` without writing RPATH (non-PIE `ET_EXEC`), installs 1024px icons to `512x512@2/apps` + `512x512/apps`, and validates desktop/GSettings/GIO/ELF invariants at build time.
- **Metadata**: Every `pkgs/by-name/<name>/package.nix` must provide a non-empty `meta.description` (checked by `den-invariants`).

### Flake inputs

- Declare bootstrap inputs in `modules/flake-parts/flake-file.nix` and feature inputs in the consuming aspect module via `flake-file.inputs.<name>`.
- Regenerate `flake.nix` with `just write-flake` (never edit `flake.nix` directly). Maintain `follows` explicitly (`auto-follow` is disabled).

## Repo-Specific Boundaries

Enforced by `checks.<system>.den-invariants` in `modules/flake-parts/checks.nix` (run via `just verify-den`):

1. **No global `den.batteries.host-aspects`**: `den.default` does not enable `host-aspects` globally. A host aspect's `homeManager` or `user` class does not project to arbitrary users unless that user opts in (currently only `modules/users/loss.nix` includes `den.batteries.host-aspects`).
2. **No `nixos` in user root aspects (`den #694`)**: Transitive `includes` of user root aspects (e.g., `den.aspects.loss`) must contain only `homeManager`/`user` classes, never `nixos`. This workaround avoids the `den #694` transition expiring 2027-01-01.
3. **No double-included mixed aspects**: An aspect containing both `nixos` and (`homeManager` or `user`) belongs in the host's `includes` only—never in both host and user `includes`.
4. **Host entity metadata stays on `den.hosts`**: `displays`, `gpu`, `storage`, and `primaryDisplay` belong in `den.hosts.<system>.<host>` (e.g., `modules/hosts/mechrevo-nixos-noctalia/default.nix`). Putting them on `den.aspects.<host>` is silently ignored.
5. **Overlay purity**: `overlays.default.local` and `pkgs.extend overlays.default` must stay recursion-free and export exactly `pkgs/by-name/*`.

## Verification Split (Megamerge & Tracks)

- Follow `.agents/skills/verify-tiers/SKILL.md` to match check cost to blast radius: skip Nix flake eval and `just fmt` on Tier 0 trivial edits (`just verify-fast` + `nix-instantiate --parse` only); run `just verify-den` / `just verify` only when Den wiring or multi-file module/package behavior changes.
- **Integration node (Tier L)**: Run full system build once via `just os-build .#<host>`.
