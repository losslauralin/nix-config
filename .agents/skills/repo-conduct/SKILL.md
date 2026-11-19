---
name: repo-conduct
description: The conduct rules specific to this nix-config repository that cannot live in the generic agent-collab skill — the whole-tree formatter, aspect names living inside files, flake.lock ownership, store paths as evidence. Read agent-collab first; this file only adds what is true of this repository alone.
---

# Conduct specific to this repo

General agent conduct — write isolation, verification rights, commit scope, what
a check may cost — is the `agent-collab` skill. This file adds only what is true
of *this* repository.

- **`just fmt` writes the whole tree.** Use `nix fmt <files>` when you changed a
  few files. A `just fmt` run counts as a write under the isolation rules and its
  output never joins a scoped commit.
- **Aspect names live inside the files**, not in the directory structure
  (`lossilk.desktop._.gui` does not correspond to the path). `git mv` is
  therefore safe, but a wrong aspect name is invisible to `ls`: after moving a
  file, verify the aspect still evaluates. `git mv` must be paired with
  `git add`, or import-tree does not see the file and it silently leaves
  evaluation.
- **`flake.lock` is updated in the main checkout only**, or branches conflict on
  it. It is one lock shared by every host, so a full `nix flake update` also
  moves inputs this host never uses.
- **`/nix/store/**` is read-only evidence, never a target**: do not build or
  evaluate a store path just to see what is inside it.
