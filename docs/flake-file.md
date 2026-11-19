# flake.nix Is A Generated File

`flake.nix` is a product. Its first two lines say DO-NOT-EDIT, and the file that
generates it owns every input, every follow and the nixConfig block:

    modules/flake-parts/flake-file.nix   →   flake-file.inputs / nixConfig / outputs

That module is the single source of truth. Editing `flake.nix` by hand produces a
tree that looks right until the next regeneration throws the edit away.

Declaration goes in `flake-file.inputs`, which is a flake-parts option, so a
module under `modules/` can carry the inputs it needs. Today all of them sit in
`modules/flake-parts/flake-file.nix`; add the next one there unless you are
deliberately moving a group of them next to the code that uses it.

## Regenerating: `just write-flake`

    just write-flake

It runs `nix run .#write-flake`, where `write-flake` is one of the
`packages.<system>` entries that `flake-file`'s `flakeModules.default` adds — not
an `apps.<system>` entry, so do not document it as an app.

The semantics are rsync's: **no output means nothing changed.** Regeneration
compares before it writes, leaves no temporary directory behind, and does not
touch `flake.lock`. A run that prints nothing is a success, not a silent failure.

Run it in the same commit as any change under `flake-file` — inputs, follows,
description, nixConfig, outputs, formatter, or the do-not-edit header. A commit
that only touches other files under `modules/` does not need it.

Declaring a new input and evaluating it for the first time is expected to make
nix append a `flake.lock` entry on its own, which needs the network. **That has
not been measured here** — treat it as unverified and check `git status` after the
first eval rather than assuming the lock stayed put.

## What a missed regeneration looks like

Measured on `main` at `913dfc9`: add one line to `flake-file.inputs` —

```nix
probe.url = "github:NixOS/nixpkgs/nixos-unstable";
```

— and do **not** regenerate, then run `NO_NOM=1 just check`:

```text
error: failed to build attribute 'checks.x86_64-linux.check-flake-file', build of '/nix/store/a9dik89x7bn5rw5l9dks1csmn677ij0k-check-flake-file.drv^*' failed: Cannot build '/nix/store/a9dik89x7bn5rw5l9dks1csmn677ij0k-check-flake-file.drv'.
       Reason: builder failed with exit code 1.
       Output paths:
         /nix/store/2n932ch73ajfpkpkgyw04y9mvrh41h0c-check-flake-file
       Last 10 log lines:
       > --- /nix/store/cii7i7wg0a3fay62xrc2k7hla7fq7mkm-flake-root/flake.nix   1970-01-01 00:00:01.000000000 +0000
       > +++ /nix/store/97pwlvb6irwp9a2vdd92hcgidb9fzzr8-flake-formatted       1970-01-01 00:00:01.000000000 +0000
       > @@ -91,6 +91,7 @@
       >      };
       >      nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
       >      pkgs-by-name-for-flake-parts.url = "github:drupol/pkgs-by-name-for-flake-parts";
       > +    probe.url = "github:NixOS/nixpkgs/nixos-unstable";
       >      rust-overlay = {
       >        url = "github:oxalica/rust-overlay";
       >        inputs.nixpkgs.follows = "nixpkgs";
       For full logs, run:
         nix log /nix/store/a9dik89x7bn5rw5l9dks1csmn677ij0k-check-flake-file.drv
error: recipe `check` failed with exit code 1
```

Removing the line and running the same command prints `all checks passed!`.

Three things this output does not spell out:

1. **`check-flake-file` was the only failing check.** Every other check passed in
   the same run.
2. **A tree with a missing regeneration evaluates clean.** `just check`,
   `just os-build` and every `nix build` read the `flake.nix` on disk, so the new
   input simply does not exist for them. `check-flake-file` is the only thing that
   speaks, because it is the only thing that diffs the on-disk file against what
   `modules/` should generate. Missing a regeneration is not a build failure; it
   is a check that fails while the build looks fine.
3. **The diff names the missing lines, it does not write them.** The fix is
   `just write-flake`, then `just check` again.

## No second line of defence in git hooks

Decided in the `flake-file` work and not revisited: do not add a hook that
regenerates `flake.nix`. There is no devshell here, so nothing installs a hook
into `.git/hooks`; `checks.pre-commit` runs in a read-only sandbox, where writing
`flake.nix` only adds a failure mode; and `check-flake-file` already covers the
same ground and reports which lines are missing. Two gates for one rule is how
the second one rots.
