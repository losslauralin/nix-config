# Declarative git hooks via cachix/git-hooks.nix.
#
# Hooks intentionally reuse the project's existing treefmt-nix configuration
# (see modules/flake-parts/formatter.nix) — fmt + static lint
# (alejandra/deadnix/statix/shellcheck/ruff-check) are all treefmt formatters,
# so a single `treefmt` hook covers everything we need pre-commit.
#
#   pre-commit  → treefmt (--fail-on-change): format + static lint
#
# Heavy validation (`nix flake check`) is not part of any hook.
# Run `nix flake check --no-warn-dirty` manually before push when desired.
#
# There is no devshell any more, so nothing installs this into .git/hooks.
# The check still has teeth: the git-hooks flake module adds
# `checks.pre-commit = config.pre-commit.settings.run` (check.enable defaults
# to true), so `nix flake check` — and therefore `just check` — runs treefmt
# over the tree in a sandbox. For the same validation on demand:
# `just fmt` to write, `just lint` to report.
#
# Regenerating flake.nix (`just write-flake`) deliberately gets no second
# defence in here. A hook cannot be installed without a devshell, and a
# `checks.pre-commit` step that rewrote flake.nix would only add a failure
# mode on top of the read-only sandbox it runs in. `checks.check-flake-file`
# already fails on a stale flake.nix and prints the exact diff — same
# signal, better message. The source of truth for that file:
# modules/flake-parts/flake-file.nix.
{inputs, ...}: {
  imports = [
    inputs.git-hooks.flakeModule
  ];

  flake-file.inputs.git-hooks = {
    url = "github:cachix/git-hooks.nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  perSystem = _: {
    pre-commit.settings = {
      hooks = {
        treefmt = {
          enable = true;
          # Native integration — already runs in --fail-on-change mode.
          #
          # Excludes must be repeated here, not only in formatter.nix: this
          # hook runs with pass_filenames=true, so pre-commit hands treefmt an
          # explicit file list. treefmt only applies its own `excludes` when it
          # walks directories itself — with explicit paths it formats
          # everything it is given. The generated pre-commit config
          # `exclude` regex is what actually filters that list.
          # Keep this in sync with treefmt excludes in formatter.nix.
          excludes = [
            "^\\.agents/skills/"
          ];
        };
      };
    };
  };
}
