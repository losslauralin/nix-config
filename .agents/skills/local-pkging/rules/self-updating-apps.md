---
title: Apps That Update Themselves
impact: CRITICAL
impactDescription: A successful self-update inside a store path corrupts it
tags: self-update, store, corruption, pkexec, wrapper
---

# Apps That Update Themselves

Some upstream apps download a newer build of themselves and swap it in over
the binary they are running. On NixOS that swap lands **inside a store path**,
and a store path whose bytes no longer match the hash Nix recorded is
corruption: the path fails verification, and anything reading it afterwards
gets a binary with no name Nix recognises.

The store path being read-only is not the protection it looks like. Apps
decide whether they may update by *writability*, and then fall back to asking
for root. The shape, from a Go app (`yetone/magpie`):

```go
// may I write here at all?
func Writable(dir string) bool {
	f, err := os.CreateTemp(dir, ".update-*")
	if err != nil { return false }
	f.Close(); os.Remove(f.Name()); return true
}

// can I become root if not? on Linux: is a polkit prompt available?
func CanElevate() bool { _, err := exec.LookPath("pkexec"); return err == nil }

// the test the app actually makes
stuck := Writable(dir) || CanElevate()
```

Inside a store path `Writable` is false but `pkexec` is on `PATH`, so the app
concludes it *can* update. It downloads the next upstream release and, on
quitting or restarting, runs the swap through `pkexec`. That write succeeds
and breaks the path.

## Check for it before choosing a route

- Does the app have an updater? `grep -rn "update" --include='*.go' .`,
  a `NoAutoUpdate`-style setting, or an `update` subcommand.
- Is there a disable switch? `grep -rn "LookupEnv\|Getenv" --include='*.go' .`
  and the settings schema. A feed URL override usually exists even when a
  disable switch does not.
- Does upstream already refuse for a package manager? Grep for `/Cellar/`,
  `brew upgrade`, `apt`, `snap`, `winget`. That branch is the idiom to extend.

## Handling it, in order

1. **Extend upstream's own package-manager branch to the store path** — the
   cleanest fix, and it needs a **source build**: a stripped prebuilt binary
   cannot be patched, so a repacked `.deb`/AppImage can only be worked around.
   Add the store to whatever predicate already refuses for Homebrew, and give
   it a message naming the real update route (`nix flake update`, the
   package's `updateScript`).
2. **Otherwise point the update feed at a dead address** with `makeWrapper`.
   The app then fails its check instead of downloading. Cost: the app's own
   "check for updates" UI reports a connection error forever. Say that in the
   derivation comment so it reads as a decision, not a bug.
3. **Seeding a settings file is not enough.** Writing `noAutoUpdate: true` into
   the app's config stops the scheduled check and nothing else — a user
   clicking "check for updates" goes down the same download-and-swap path.

## Then record the decision

Put the guard and its reason in the derivation — a `meta.longDescription`
line or a comment above `postPatch`. A reader who bumps the version later
will otherwise ship the app without it, and the corruption returns silently,
months later, on whichever machine first takes an update.

Never let the derivation invoke the app's updater during a build, and never
run the packaged binary's update path from an agent session to see what it
does: the first successful swap is the damage.
