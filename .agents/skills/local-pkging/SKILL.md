---
name: local-pkging
description: Package upstream software as a repo-local Nix package in this nix-config — building one from source under pkgs/by-name when nixpkgs lacks it, repackaging an upstream binary or AppImage, fixing a prebuilt binary that fails at runtime or renders wrong on NixOS, or bumping an existing local package to a new upstream version.
---

# Local Package

Purpose: turn one upstream artifact into one derivation under `pkgs/by-name/<name>/`, wire it into configuration thinly, and leave activation to the user.

`rules/` is the packaging reference — source builds, archive formats, `autoPatchelfHook`, phases, wrappers, FHS. Its snippets are illustrative, and where one disagrees with this file this file wins: `finalAttrs` rather than `rec`, dependencies as function arguments rather than `{ pkgs }` plus `with pkgs`. The nearest repo package under `pkgs/by-name/` is the last word on style.

## Branches

Choose the route from what upstream ships:

| Upstream ships | Route | Read |
|---|---|---|
| source | build it | `rules/source-builds.md` |
| a bare binary or an archive | repack with `autoPatchelfHook` | `rules/essential-pattern.md`, `rules/archive-formats.md` |
| an AppImage | `appimageTools.wrapType2` — no FUSE, no `appimage-run` | `rules/appimage.md` |
| something nixpkgs already has | nothing to package | `nh search packages <q>` |
| an app that replaces its own binary | source build, and guard the store | `rules/self-updating-apps.md` |

## Steps

1. **Read the local pattern.** `AGENTS.md`, `CONTEXT.md`, `modules/flake-parts/nixpkgs.nix`, and the nearest package under `pkgs/by-name/`: a binary repack (`piliplus`), a Go build (`gf`), a data-only package (`rime-wanxiang`).

   Completion: you can name the example you are copying, its file layout, and the route you chose.

2. **Fix the facts before writing.** Version, artifact URL, runtime dependencies, and build recipe come from the user, the upstream repo at the pinned revision, or `nh search` — never from a store path or a guess. Three questions decide the shape:
   - Does upstream publish a versioned artifact, or only a rolling tag / `latest` URL? (`rules/version-management.md`)
   - Does the app update itself at runtime? (`rules/self-updating-apps.md`)
   - Does the artifact's name or contents change with the version?

   Completion: every fact in the derivation traces to the user, upstream, `nh search`, or a repo file — and each one you could not settle became a question to the user.

3. **Get approval for `pkgs/*`.** `AGENTS.md` requires explicit confirmation before editing `pkgs/*` or `flake.lock`; `flake.nix` is generated and not an edit target. Ask, then edit.

   Completion: the user approved the package directory before the file was created.

4. **Write `pkgs/by-name/<name>/package.nix` (and `source.json` for GitHub Releases).** `package.nix` owns build/unpack/install/wrapper logic and `meta`; for GitHub Release artifacts, co-locate release metadata (`repo`, `assetRegex`, `channel`, `version`, `tag`, `asset`, `hash`) in `pkgs/by-name/<name>/source.json` and call `callPackage ../../lib/fetchGitHubRelease.nix {} ./source.json` instead of inlining URLs or `passthru.updateScript`. `scripts/up-pkgs.py` discovers `*/source.json` automatically with zero external registry edits (set `"autoUpdate": false` + `"reason"` when a release needs manual review, like `rime-wanxiang-gram`). Repo style beats the vendored snippets: dependencies as function arguments (`{ lib, callPackage, ... }:` under `callPackage`), `finalAttrs` when deriving attributes from `finalAttrs`, `meta.mainProgram` when the command is not `pname`. For MyGo (Go + GTK3/WebKitGTK non-PIE `ET_EXEC`) desktop repacks, use `callPackage ../../lib/mkMyGoApp.nix {}` (as in `pulse` and `mygo-music`) instead of duplicating wrapper/patchelf/icon boilerplate.

   The two routes write different bodies, and both carry their own hazard:
   - **Source build** — `fetchFromGitHub` pinned to a `rev`, the language builder and its dependency hash, and the build tags and ldflags taken from upstream's own recipe. `rules/source-builds.md`.
   - **Binary repack** — `source.json` + `fetchGitHubRelease.nix` (or one `fetchurl` for non-GitHub-Release artifacts), `autoPatchelfHook` (or `mkMyGoApp` for non-PIE Go binaries), a `buildInputs` list read off `ldd`, and `meta.sourceProvenance = [lib.sourceTypes.binaryNativeCode]`. Whether the artifact URL is versioned decides what the bump will cost: `rules/version-management.md`.

   Completion: no Den aspect or module holds derivation logic, and the package directory is the only place the upstream URL and hash appear.

5. **Track it before anything evaluates it.** `git add pkgs/by-name/<name>/` — `pkgs-by-name-for-flake-parts`, import-tree, and flake pure eval ignore untracked `.nix` and `source.json` files (`just verify-fast` fails if missed).

   Completion: `git status --short` shows the package files as `A`, not `??`.

6. **Wire the consumer thinly.** A new aspect file following `modules/ai/cc-switch.nix` or `modules/desktop/input/fcitx5-rime-wanxiang.nix`: reference `pkgs.local.<name>` directly inside the class module (`den.default` injects `flake.overlays.default` into `nixpkgs.overlays` across `nixos` and `homeManager`, while keeping nixpkgs attributes like `pkgs.piliplus` and `pkgs.gf` unshadowed). No outer `{inputs, ...}:` closure is needed just for a local package. Aspect mechanics, and who owns the include site, are `add-aspect`'s §Parallel Work.

   Completion: the consumer diff is wiring and configuration only — no packaging, no source-layout fix.

7. **Format and validate.** Follow `verify-change`: `just fmt <changed files>`, `just lint <changed files>`, `just verify-fast`, `NO_NOM=1 just nb .#<name>`. `NO_NOM=1 just check` only when the user asks for it.

   Completion: validation passed, or the exact failing command and its output are reported — with an external failure (mirror, certificate, network) reported as itself, never worked around by changing package code.

8. **Prove the wiring by evaluating, not by reading.** See [Verifying the wiring](#verifying-the-wiring).

   Completion: the package appears in the evaluated configuration and resolves to the local derivation.

9. **Hand activation to the user.** `just os-switch`, and any behaviour that appears only after it, are theirs. Say so and stop.

   Completion: the user has the command to run and knows what it will and will not change.

## Verifying the wiring

Compare the package inside the evaluated configuration against the standalone one:

```sh
nix eval --raw '.#nixosConfigurations.<host>.config.home-manager.users.<user>.home.packages' \
  --apply 'ps: builtins.concatStringsSep "\n" (map (p: p.pname or p.name) ps)' | grep <name>
```

Then compare that entry's `outPath` with `.#packages.<system>.<name>` to prove it is the local derivation and not a nixpkgs package of the same name.

An aspect is only *defined* when its file is imported by import-tree, and only *takes effect* through an include — a host with no include is expected to lack the package.

## Rules

- `/nix/store/**` is a build output, not a source — §"The Store Is Not A Source" in `AGENTS.md` says why; nothing here narrows it.
- Never run a build-time-interpolated script inside the real home directory. `HOME=…` does not isolate a path Nix expanded at build time; run it in a copy or with a substituted home.
- Interactive and privileged commands belong to the user. Builds and evaluation are fine; `just os-switch` is not.

## Reference

| Rules file | Reach for it when |
|---|---|
| `source-builds.md` | building upstream source — pinning a revision, the dependency hash, upstream's recipe |
| `essential-pattern.md` | unpacking a `.deb` or other archive — the base shape |
| `archive-formats.md` | `.rpm`, `.tar.gz`, `.zip` extraction |
| `dependencies.md` | deciding `nativeBuildInputs` against `buildInputs` |
| `source-files.md` | local path against `fetchurl` |
| `version-management.md` | the version in filenames, and re-pinning a hash after an upstream re-upload |
| `finding-libraries.md` | a binary will not start; which library is missing |
| `nix-alien.md` | libraries will not resolve — try this before hand-mapping them |
| `quick-testing.md` | running a binary before packaging it (`steam-run`) |
| `troubleshooting-autoPatchelf.md` | `autoPatchelf` errors and their logs |
| `common-mistakes.md` | a pitfalls pass over a draft derivation |
| `electron-apps.md` | Electron or Chromium-based apps |
| `build-phases.md` | custom phases and pre/post hooks |
| `wrapper-programs.md` | `wrapProgram`, environment variables, default flags |
| `advanced-fhs-env.md` | `autoPatchelf` fails outright |
| `appimage.md` | the upstream artifact is an AppImage |
| `self-updating-apps.md` | the app replaces its own binary at runtime |
| `gtk-webview-nixos-fix` (skill) | a GTK/WebKitGTK app renders wrong, or dies when a dialog opens, while its backend is healthy |
