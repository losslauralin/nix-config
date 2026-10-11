---
name: nix-eval-recursion
description: Infinite recursion in Nix evaluation. Use when an eval aborts with "infinite recursion encountered" (nix eval, nix flake check, a build); when writing or reviewing an overlay in the final-prev form whose returned attribute set derives from `final`; when a call must produce an attribute set for flake-parts (`withSystem`, `getSystem`); or when a value is forced earlier than expected because a set pattern demanded it.
---

# Infinite recursion in Nix evaluation

Purpose: recognise the one shape that produces `error: infinite recursion
encountered` in this repo's Nix, fix it at the structure rather than by
rewriting `final` to `prev`, and know which facts come from the language
manual rather than from guessing.

The error is a **value-level cycle**: evaluating a value requires that same
value again. It is cheap and detected quickly — unlike `stack overflow`, which
is a call-depth problem (`max-call-depth`). The manual covers both under
[Evaluation](https://nix.dev/manual/nix/latest/language/evaluation).

## The evaluation model

Four facts decide every case here.

**Weak head normal form.** Evaluation reduces only the outermost constructor.
`{ local = <unforced>; }` is therefore a value immediately, while the thing
inside it is not.

**Shape comes before contents.** Merging attribute sets (`//`), selecting from
one, and matching one against a function's argument pattern all need its
**shape** — its names. None of them need the values.

**A literal's names are in the text.** `{ local = ...; }` is known to be named
`local` without evaluating the body. Two exceptions:

- Interpolated names are computed, so they are forced while the set is built:
  `{ ${bar} = 123; }`. If such a name evaluates to `null`, the attribute is
  simply left out — that is the idiom behind `modules/den/default.nix`'s
  `${if class == "nixos" then "nixos" else null} = { ... };`.
- A **function call's** names are not in the text. Learning them requires
  running the call.

**A set pattern is strict in its argument.** `{ config, ... }: ...` must check
the argument's type and names, so it forces the argument to WHNF. The manual
states this directly, and the asymmetry is the whole lever:

```nix
let f = { ... }: "ok"; in f (throw "kablam")        # => error: kablam
let f = orig@{ x, ... }: "ok";
in f { x = throw "error"; y = throw "error"; }      # => "ok"
```

A set pattern adds no strictness beyond WHNF of the argument set — but WHNF of
the *argument expression* is exactly what a cycle needs to be forced.

Put together, the cycle is: **the shape needs a call, the call's argument is
strict, and that argument needs the value whose shape is being asked for.**

## The instance in this repo

`modules/flake-parts/nixpkgs.nix`, publishing the repo's local packages as an
overlay. This form recurses:

```nix
default = final: _prev:
  withSystem final.stdenv.hostPlatform.system ({config, ...}: {
    local = config.packages;
  });
```

The overlay's body is a **call**. To learn the overlay's names, Nix runs
`withSystem`, whose first argument is a lookup key
(`flake-parts`' `withSystem = system: f: f (getSystem system).allModuleArgs`),
so `final.stdenv.hostPlatform.system` is forced. Forcing it asks for `final`,
whose shape includes this overlay's result.

Returning a **literal** breaks it, and keeps `final`:

```nix
default = final: _prev: {
  local = withSystem final.stdenv.hostPlatform.system ({config, ...}: config.packages);
};
```

The names `local` are now read from the text, so nothing forces `final.stdenv`
to compute the shape. `prev.stdenv.hostPlatform.system` also silences the
error, but only by removing the dependency — it leaves the structural cause in
place, and the literal form matches how den's own docs write this overlay.

## Diagnose

1. **Read the error where it is raised**, not the tail of the trace. Nix says
   which expression re-entered itself; the outermost frame is rarely it.

2. **Name the shape and the value.** Write down what needs names, and which
   value the names must be computed from. A cycle always has both halves.

3. **Find the strict point.** Between them sits something that forces: a set
   pattern, a lookup key, an interpolated attribute name, arithmetic, a
   `builtins` predicate (`isAttrs`, `typeOf`, `attrNames`).

4. **Move the call out of the shape position**, or make the dependency lazy.
   Returning `{ local = <call>; }` instead of `<call> ({ local = ...; })` is
   the usual fix: it puts the call in a value, where it is not needed to
   determine the names.

5. **Confirm with a minimal reproduction** before writing any cause down — two
   `nix eval --impure --expr` runs, one per form, is enough. The manual
   (Evaluation, and Syntax → Attribute Set) answers the language questions
   directly; read the framework source for the rest, since `withSystem`,
   `getSystem`, and `overlays` are ordinary Nix.

## Verify

The fix is confirmed by evaluating both consumption paths, not by the absence
of the error. For the overlay above:

```bash
nix eval --impure --expr '
  let f = builtins.getFlake (toString ./.);
  in (import f.inputs.nixpkgs { system = "x86_64-linux"; overlays = [ f.overlays.default ]; }).local'
```

Also check `base.extend f.overlays.default`, since an overlay reaches a
package set through both `.extend` and `nixpkgs.overlays`. A full evaluation
reaches it a third way: the overlay is also evaluated as a flake output.

## Stop Rules

- Write a mechanism into a comment only after the manual or a minimal
  reproduction confirms it. A guessed cause outlives the session and is read
  as fact by the next reader; this file's own repo shipped one and had to
  correct it.
- When the cycle involves a framework call, read that call's definition before
  reasoning about it. `withSystem` is nine lines and settles the question.
- If a reproduction would need `/nix/store/**` as evidence, stop and ask;
  evaluate from the flake instead.
