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

1. **Read the local pattern.** `modules/flake-parts/nixpkgs.nix`, and the nearest package under `pkgs/by-name/`: a binary repack (`piliplus`), a Go build (`gf`), a data-only package (`rime-wanxiang`).

2. **Settle the facts.** Version, artifact URL, runtime dependencies, and build recipe come from the user, the upstream repo, or `nh search`. Three questions decide the shape:
   - Does upstream publish a versioned artifact, or only a rolling tag / `latest` URL? (`rules/version-management.md`)
   - Does the app update itself at runtime? (`rules/self-updating-apps.md`)
   - Does the artifact's name or contents change with the version?

3. **Get approval for `pkgs/*`.** `AGENTS.md` requires explicit confirmation before editing `pkgs/*`, `flake.nix`, or `flake.lock`. Ask, then edit.

4. **Write `pkgs/by-name/<name>/package.nix`.** This file is the single source of truth for fetch, unpack, install layout, wrapper deltas, `passthru.updateScript`, and `meta`. Repo style beats the vendored snippets: dependencies as function arguments (`{ lib, fetchurl, ... }:` under `callPackage`), `finalAttrs` rather than `rec`, `meta.mainProgram` when the command is not `pname`, and `passthru.updateScript = nix-update-script {}` for anything with a versioned upstream.

   The two routes write different bodies, and both carry their own hazard:
   - **Source build** — `fetchFromGitHub` pinned to a `rev`, the language builder and its dependency hash, and the build tags and ldflags taken from upstream's own recipe. `rules/source-builds.md`.
   - **Binary repack** — one `fetchurl` for the artifact, `autoPatchelfHook`, a `buildInputs` list read off `ldd`, and `meta.sourceProvenance = [lib.sourceTypes.binaryNativeCode]`. Whether the artifact URL is versioned decides what the bump will cost: `rules/version-management.md`.

   Completion: no Den aspect or module holds derivation logic, and the file is the only place the upstream URL and hash appear.

5. **Snapshot it before anything evaluates it.** Run `jj --no-pager st`. Any `jj` command snapshots the working copy and exports it to `.git`, which is the view `pkgs-by-name-for-flake-parts` reads — so that one command tracks the file and `git add` is never needed alongside it. Without `.jj/`, fall back to `git add pkgs/by-name/<name>/package.nix`.

6. **Wire the consumer thinly.** A new aspect file following `modules/desktop/input/fcitx5-rime-wanxiang.nix`: consume `pkgs.local.<name>` inside the class module. Den injects `pkgs`, `lib`, and `config` into class modules — **not** `inputs`, so a class-module signature that asks for it fails evaluation. Aspect mechanics are `add-aspect`'s; leave the host/user include list to the user.

   Completion: the consumer diff is wiring and configuration only — no packaging, no source-layout fix.

7. **Format and build.** `just fmt <changed files>` for `.nix` changes — it goes through `nix fmt`, so it costs a flake eval plus formatter instantiation, not milliseconds. `NO_NOM=1 just build .#<name>` proves the derivation. Report a failure as it came, with the command and its output — an external failure (mirror, certificate, network) stays external and is not worked around by changing package code.

8. **Hand activation to the user.** `just os-switch` is theirs. Say so and stop.

## Rules

- `/nix/store/**` is off limits; `AGENTS.md`'s Hard Stop is authoritative.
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
