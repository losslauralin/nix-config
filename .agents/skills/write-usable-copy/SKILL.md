---
name: write-usable-copy
description: Prose a human reads in this nix-config — comments, README/CONTEXT/docs, script messages, replies to the user. Use when writing, reviewing or rewriting such text, when a note restates what the code already says or went stale after a version bump, or when a message has to name the fix.
---

# Write Usable Copy

Adapted from [`eric-design-skill`](https://github.com/AkaraChen/eric-design-skill/tree/main/skills/write-usable-copy). Its UI-control sections (button labels, toggles, placeholders, empty states) stay upstream: this repo writes no UI strings. What remains applies to comments, `*.md`, script messages and replies.

The reader is tired and has a task. Clear and brief beats clever. **Delete every word that does no work** — in that order: delete, reuse what the repo already has, then add.

Scope: this skill is text a human reads. Text an agent reads — a skill, `AGENTS.md`, a pointer line — and commit messages are outside it.

## Recon the voice first

Read the text nearby before writing or reviewing it. Follow `CONTEXT.md` §Language: all repository text (`modules/**` comments, script messages, `*.md`, commit messages, and identifiers) is English, while replies to the user are Chinese. One name per thing, the same one the code and `git log` use. The deliberate voice — dense, why-first, direct — is not a defect; raise a departure only when it breaks a convention, an ambiguity, or a translation.

## What earns a comment

A comment pays off three ways:

- an outside fact the code cannot show — a dependency's behavior, a wire format, what a pinned version does;
- **why** this choice over the obvious one, including the trap that forced it;
- where to look when it breaks — the check, the log, the assertion that fails.

Anything the reader sees by reading the next ten lines goes there instead: the code, the names, the route, the file's own shape.

Version-tied statements name the version (`since v0.2.19`), so the next bump makes them visibly stale. A statement that can name no version and submits to no check stays unwritten.

## Pointers name their destination

"See `pkgs/by-name/qq/qq/package.nix`" fails: that path exists inside nixpkgs' source tree, and this machine's copy means `/nix/store`, which `AGENTS.md` forbids. Name the fact itself, or name a place the reader can open — the upstream repo at the locked revision. A pointer to something unreadable is worse than no pointer.

## Address the reader

Write to the reader, not about them: no "the user" in instructional text. In an error, "Unable to load" beats "We're having trouble loading" — a first person voice reads as deflection and invites the question of who "we" is.

## Plain words

Words a tired reader gets on the first pass: idioms, untranslatable humor and jargon cost more than they carry. Delete the sentence before trimming its words — a sentence that changes nothing is a no-op, and trimming it only keeps the cost smaller.

## Messages name the fix

A message is an instruction placed beside what failed, built from the cause and the next action:

```
qq.desktop: missing, upstream layout changed
```

Keep it calm and literal, and phrase the action positively: `remove only .desktop` over `do not touch the package`.

## Reviewing text

**Severity.** `HIGH` misleads — it asserts something removed or unreachable. `MEDIUM` breaks terminology, voice or a house convention. `LOW` is isolated wording.

**Verification.** Source alone is enough; no runtime check is required. A claim you cannot check is **Not verified**, never a finding.

**Format.** One row per root cause, listing every location it appears in, ordered by severity:

| Severity | Location | Before | After | Why |
| --- | --- | --- | --- | --- |

`Location` is `path/to/file:line`; `Why` names the principle and the cost to the reader. End with `Block` while any `HIGH` stands, otherwise `Approve`, leaving the rest in the table as work to do. Text you did not read stays out of the verdict. With nothing to report, say `No actionable writing findings`.

## Stop Rules

- A review is read-only; write the edit when the user also asks for the implementation.
- Wording never licenses behavior. A comment that no longer matches the code is a code question — put the question before rewriting either half.
- One file, one owner: a rule stated here is not restated in the comments it governs, and commit messages stay out of this file.
- A `HIGH` found in a file the user did not ask about gets reported, not fixed.
