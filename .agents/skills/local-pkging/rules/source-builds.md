---
title: Source Builds
impact: HIGH
impactDescription: The route without autoPatchelf — language builder, dependency hash, upstream recipe
tags: source, buildGoModule, vendorHash, fetchFromGitHub, updateScript
---

# Source Builds

When upstream ships source, build it. `autoPatchelfHook` and the `ldd` loop
belong to the other route; nothing in this file uses them.

## The shape

Three things per language — the builder, the dependency hash, and how the
version reaches the binary:

| Language | Builder | Dependency hash | Version in |
|---|---|---|---|
| Go | `buildGoModule` | `vendorHash` (`null` with a `vendor/` directory or no deps) | `ldflags = ["-X main.version=${version}"]` |
| Rust | `rustPlatform.buildRustPackage` | `cargoHash` | upstream's own scheme |
| Node | `buildNpmPackage` | `npmDepsHash` | — |

pnpm and yarn take their own fetch helpers instead of `npmDepsHash`. Python,
C and C++ have no lock hash at all — their dependencies come from nixpkgs as
packages, so the builder is `buildPythonPackage` or plain `stdenv.mkDerivation`
and there is nothing to pin. Check the toolchain exists in the *pinned* nixpkgs
(`nh search packages`), including the language version `go.mod`, `Cargo.toml`
or `.nvmrc` demands: it is a real reason a source build is off the table, and
the repo has one — `pkgs/by-name/piliplus/package.nix` documents at length why
upstream's Flutter fork could not be built and the repack route was taken
instead.

## Pin the revision, not the tag

```nix
src = fetchFromGitHub {
  owner = "yetone";
  repo = "magpie";
  rev = "dde3a31a3d825de3dbbcfd614e20c386e83f0d03";
  hash = "sha256-...";
};
```

`rev` plus `hash` is content; `tag = "v${version}"` is a name upstream can move.
Get the commit with `git ls-remote --tags <url> 'refs/tags/<tag>'` — an
annotated tag prints both `<sha> refs/tags/x` and `<sha> refs/tags/x^{}`, and
the `^{}` one is the commit. Let `version` name the tag in a comment rather
than in `src`.

## The dependency hash is one build, not arithmetic

Put `lib.fakeHash` there and build once. The failure names the real one:

```
error: hash mismatch ... got: sha256-…
```

Paste that in. Then stop hand-editing it at all: with
`passthru.updateScript = nix-update-script {}` on the package, `nix-update
<name>` moves `version`, `rev` **and** the language dependency hash together,
recognising `vendorHash`, `cargoHash`, and `npmDepsHash` by name. That is the
whole answer to a dependency hash being expensive to maintain.

Reach for `gomod2nix` only when bumps are frequent enough that per-module
caching pays for the extra flake input and a `gomod2nix.toml` that every bump
must regenerate. For a dependency set in the tens, `vendorHash` is the cheaper
of the two, and it is one line rather than two moving parts.

## Read upstream's own recipe first

Their `Makefile`, `.github/workflows/`, `Dockerfile`, and language manifest
name the build tags, the ldflags, the cgo needs, and the entry point. Mirror
them:

- **Build tags are usually load-bearing.** An omitted `production` or `gtk3`
  changes behaviour, not just size.
- **`#cgo pkg-config:` lines name the `buildInputs`.** Along with
  `pkg-config` itself in `nativeBuildInputs`.
- **Version and trimming** come from their `-ldflags` and `-trimpath`; a build
  that skips the version flag ships a binary that cannot say what it is.

## What this route gets you over a repack

| | Source build | Binary repack |
|---|---|---|
| Provenance | nothing to declare | `meta.sourceProvenance = [lib.sourceTypes.binaryNativeCode]` |
| Runtime deps | the builder's dependency hash | `autoPatchelfHook` plus a `buildInputs` read off `ldd` |
| Self-update guard | possible — patch the source (`self-updating-apps.md`) | impossible — a stripped binary cannot be patched |
| An upstream re-upload | irrelevant; the commit is immutable | the artifact hash breaks (`version-management.md`) |
| A deleted release | recoverable from the forge or a mirror | gone |
| Licence and maintainers | upstream declares them | read off the release page and hoped for |

Try source first. Repack when the toolchain is genuinely unavailable, and say
which of the lines above made you choose it in a comment — the next reader
will otherwise try the source build again and rediscover the wall.
