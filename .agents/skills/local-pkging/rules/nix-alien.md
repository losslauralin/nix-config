---
title: nix-alien
impact: HIGH
impactDescription: Turns a missing-library guess into a printed list and a runnable command
tags: nix-alien, libraries, fhs-env, acceleration
---

# nix-alien Before Hand-Mapping Libraries

`nix-alien` inspects a binary, works out which libraries it needs, builds an
FHS environment holding them, and runs the binary in it. It then leaves the
`default.nix` it used, which is the part worth reading: **it already names the
nixpkgs packages each missing `.so` comes from**. That mapping is the work
`finding-libraries` otherwise has you do by hand, one `ldd` line at a time.

This config installs it — `flake.nix` takes the `nix-alien` input and
`modules/dev/lang/nix.nix` puts the package on PATH.

```sh
nix-alien ./magpie-linux-amd64          # run it in an FHS env built for it
nix-alien -P ./magpie-linux-amd64       # print the default.nix it wrote, and exit
nix-alien -d /tmp/alien ./app           # write default.nix there instead of ./
nix-alien -l libssl.so ./app            # a library it did not ask for but needs
nix-alien -p ffmpeg ./app               # a package to put in the env
nix-alien -c 'libgtk' ./app             # auto-pick candidates matching a regex
```

`nix-alien-ld` is the same thing through nix-ld instead of an FHS env; it
needs `programs.nix-ld` enabled, so `nix-alien` is the one to reach for by
default.

## How to use it

1. Run the upstream binary under `nix-alien` and see whether it starts.
2. Read the `default.nix` it printed. Every package in that list is a
   `buildInputs` entry for the real derivation.
3. Translate: same packages, plus `autoPatchelfHook` in `nativeBuildInputs`,
   into `pkgs/by-name/<name>/package.nix`.

The FHS env is a **diagnostic**, not a shipping shape. It supplies the
libraries from outside; the package has to supply them itself, which is what
`autoPatchelfHook` plus a declared `buildInputs` does. Ship an FHS env only
when `autoPatchelf` genuinely fails — see `advanced-fhs-env.md`.

So the split against the neighbouring rules:

| Reach for | When |
|---|---|
| `nix-alien` | you do not yet know which packages are missing |
| `ldd` (`finding-libraries.md`) | you know some are missing and want the exact `NEEDED` names |
| `steam-run` (`quick-testing.md`) | a one-off poke at a binary, no file wanted |
| `advanced-fhs-env.md` | the app resists `autoPatchelf` and has to be wrapped |
