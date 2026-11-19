---
name: repo-conduct
description: The conduct rules specific to this nix-config repository that cannot live in the generic agent-collab skill — the whole-tree formatter, aspect names living inside files, what a lock update costs across hosts. Read agent-collab first; this file only adds what is true of this repository alone.
---

# Conduct specific to this repo

General agent conduct — write isolation, verification rights, commit scope, what
a check may cost — is the `agent-collab` skill. This file adds only what is true
of *this* repository.

- **A formatter run is a write.** `just fmt` with no path reformats the whole
  tree (`AGENTS.md` §Commands), so its output never joins a scoped commit. Use
  `nix fmt <files>` when you changed a few files.
- **A move is a rename plus a check.** Aspect names live inside the files, not in
  the directory structure, so `git mv` cannot break an include — but a wrong name
  is invisible to `ls`: after moving a file, verify the aspect still evaluates.
- **`flake.lock` is one lock for every host.** A full `nix flake update` moves
  inputs this host never uses; the main checkout updates it (`AGENTS.md`
  §Concurrent work).
