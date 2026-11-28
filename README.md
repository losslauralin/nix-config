# nix-config

My NixOS config. It uses [denful/den](https://github.com/denful/den), so most features live as aspects that hosts and users opt into. The repo currently covers a single MECHREVO laptop.

## Quick Start

```bash
just                # nix flake check (default)
just os-switch .#<host> [--ask --update] # deploy via NH
just os-build  .#<host> [--ask]          # build OS via NH without deploying
just build <installable>                 # generic nix build
just build-vm <host>                    # build VM image to /tmp/result-<host>/
just up all                             # all flake inputs + updatable local packages
just up <name>...                       # one or more of either kind, by name
just fmt / just lint                    # format only / lint only
just fmt-check                          # treefmt --fail-on-change (format + lint)
just check-all                          # fmt-check + check
just diff <host>                        # nvd diff: /run/current-system vs new build
just help                               # just -l — full recipe list
```

> On a common Linux distro: wrap with `nix shell nixpkgs#just nixpkgs#nh -c 'just ...'` when `just` or `nh` is not already available.

`flake.nix` is generated from `flake-file.inputs` (framework inputs in `modules/flake-parts/flake-file.nix`, consumer inputs next to the module that uses them): declare an input there, then run `just write-flake`. `docs/flake-file.md` has the rest, including what a missed regeneration looks like. (`vic/flake-file` was dropped earlier because its input/module sync fought with strict Nix module evaluation; `denful/flake-file` is the one in use now.)

There is no devshell: nothing auto-installs git hooks any more. Validation runs on request — `just fmt` to write formatting fixes, `just check` for the full gate.

## Hosts

| Host | Type | Platform | Desktop |
|------|------|----------|---------|
| `mechrevo-nixos-noctalia` | Bare metal (MECHREVO laptop) | x86_64-linux | Umbriel + Noctalia shell + Noctalia Greeter |

## Architecture

Den splits config into **entities** (`host`, `user`, `home`) and **aspects**: attrsets containing modules for one or more Nix classes, such as NixOS, Home Manager, or user. A host's entity and its generated aspect live together in `modules/hosts/<host>/default.nix`; the name does the binding (`den.aspects.<entity-name>`). Project language and placement rules live in `CONTEXT.md`; most `modules/` directory names are mutable category shelves, not ownership boundaries.

```
modules/
├── den/                 ← den wiring plus den.schema.* metadata interfaces
│   ├── default.nix      ← flakeModule, namespace "lossilk", framework defaults
│   └── schema/host/     ← den.schema.host metadata interfaces (display facts, etc.)
├── hosts/               ← per-host main aspects and host specs
├── users/               ← per-user main aspects
├── system/              ← OS substrate: boot, filesystems, peripherals, power, XDG
├── networking/          ← NetworkManager, SSH, tailscale, wireguard, tools
├── nix/  home-manager/  flake-parts/  ← formatter.nix, checks.nix, flake-file.nix live here
├── cli/                 ← shell family, prompt, CLI/TUI tools
├── dev/                 ← editors, git workflow, languages, project workflow
├── desktop/             ← compositor, shell, greeter, terminals, browsers, platform, appearance
├── security/  virt/  ai/
└── gaming.nix  hacking/  audio.nix
```

## Workflow

Validation is local: `just` recipes, plus `checks.treefmt` and `checks.den-invariants` inside `nix flake check`. Nothing runs it for you on commit or push, and nothing expects it after every change — run the gate when you want it.

| Stage | How |
|---|---|
| Fast static guard (~30 ms) | `just verify-fast` — untracked `.nix` / `source.json`, `source.json` schema, empty hash, forbidden patterns |
| Den & overlay invariants (~2–3 s) | `just verify-den` — runs `checks.den-invariants` |
| Format + static lint (alejandra, deadnix, statix, shfmt, shellcheck, ruff, ...) | `treefmt --fail-on-change`, run as `checks.treefmt` inside `just check`; `just fmt` to write, `just lint` for linters only |
| Module / package / overlay evaluation | `just check` (`nix flake check`) |
| Full gate (on request) | `just check-all` — formatting plus `nix flake check` |

`nix flake check` cannot use `--no-build`: the catppuccin Home Manager bottom module goes through IFD, and `--no-build` would reject the derivation it needs.

`justfile` is generated from `modules/flake-parts`. It wraps `nix flake check`, `nix build`, `treefmt`, `nvd`, `nix why-depends`, `nix-tree`, and `nix repl`. Build/check recipes use `nix-output-monitor` when stdout is a tty; set `NO_NOM=1` or pipe output to skip it. Run `just help` for the full recipe list.

### Key principles

| Rule | Why |
|------|-----|
| `den.default` = framework defaults only | `stateVersion`, `allowUnfree`, and the `define-user`/`hostname` pipeline. No desktop route, no app bundle; `host-aspects` is user opt-in. |
| Glue aspects are explicit | Hosts include supported route glue directly, for example `lossilk.desktop._.umbriel-noctalia-desktop`. This is still an ordinary Den aspect, not a separate primitive. |
| One concern per aspect, unless it is genuinely tiny | Coreutils replacements (`bat`/`eza`/`fd`/`ripgrep`) live together in `cli/utils.nix`; configured tools (`fzf`/`zoxide`) get their own file. |
| Cross-platform → user aspect; host-locked → host aspect | Shell tools go in `lossilk.cli._.*`, platform configs in `lossilk.virt`, hardware specs inline in host `nixos` block. |

### Batteries used

| Battery | Where | Effect |
|---------|-------|--------|
| `den.provides.define-user` | `den.default` | Auto-create OS users |
| `den.provides.hostname` | `den.default` | `networking.hostName` from entity name |
| `den.provides.host-aspects` | `den.aspects.loss` | User opt-in: receive `homeManager`/`hjem` classes from current host's aspect tree |
| `den.provides.primary-user` | `den.aspects.loss` | wheel + networkmanager groups |
| `(den.provides.user-shell "fish")` | `lossilk.cli._.shell._.fish` (Selection Variant) | Login shell + fish enable |

## Install (bare metal PC)

Start from a NixOS live ISO (any variant with networking).

Read the host's `_disko.nix` before running disko. The current bare-metal layout is a reinstall layout: it repartitions the target root disk.

```bash
# 1. Network (if not already up)
sudo ip link set wlan0 up
wpa_supplicant -B -i wlan0 -c <(wpa_passphrase "SSID" "password")
# or: sudo systemctl start wpa_supplicant

# 2. Disk layout — edit modules/hosts/<host>/_disko.nix first.
#    This repartitions the target disk.
git clone https://github.com/losslauralin/nix-config.git
cd nix-config
sudo nix run github:nix-community/disko -- \
  --mode disko modules/hosts/<host>/_disko.nix

# 3. Hardware probe (optional — generates facter.json for driver/module detection)
sudo nixos-facter -o modules/hosts/<host>/facter.json

# 4. Install
sudo nixos-install --flake .#<host>

# 5. Reboot
reboot

# 6. After reboot — deploy updates
just os-switch .#<host>
```

### VM test loop (avoid bare metal rebuilds)

```bash
just build-vm <host>     # build a VM image of that host's own config
just test-vm  <host>     # build + boot
```

`just build-vm <host>` builds `system.build.vm` from that host's configuration, so a
change can be exercised before it reaches the live system.

> When adding a new host, remember `git add` its files — import-tree only scans git-tracked files (see "Silent failures" in AGENTS.md).

## Directory Structure

```
nix-config/
├── flake.nix              ← generated from modules/flake-parts/flake-file.nix (do not edit)
├── flake.lock
├── justfile               ← task runner (just check/build/switch/fmt/update/…)
├── AGENTS.md              ← AI assistant context + footguns
├── CONTEXT.md             ← project context and canonical terminology
├── modules/               ← all config (auto-scanned by import-tree)
│   ├── den/               ← den wiring plus den.schema.* metadata interfaces
│   │   ├── default.nix    ← flakeModule, namespace "lossilk", defaults
│   │   └── schema/host/   ← den.schema.host metadata interfaces
│   ├── hosts/             ← per-host main aspects + host specs
│   ├── users/             ← per-user main aspects
│   ├── system/            ← OS substrate and lifecycle (pipewire, the HM daemon)
│   ├── gaming/            ← lossilk.gaming._.{min,max}
│   ├── networking/        ← network concern, including SSH
│   ├── cli/               ← lossilk.cli._.*
│   ├── desktop/           ← desktop module category shelf
│   ├── dev/               ← lossilk.dev._.*
│   ├── security/  virt/  ai/
│   └── flake-parts/       ← flake-file.nix (flake.nix is generated from it), formatter.nix, checks.nix, deploy
├── docs/                  ← research and reference notes (flake-file.md: when to regen)
├── pkgs/by-name/          ← custom packages (pkgs-by-name-for-flake-parts)
└── scripts/               ← nixdaemon-proxy.sh
```

## Technology Stack

| Technology | Role |
|------------|------|
| [denful/den](https://github.com/denful/den) | Aspect-oriented Nix framework |
| [flake-parts](https://flake.parts/) | Modular flake composition |
| [import-tree](https://github.com/vic/import-tree) | Auto-scan `modules/` (git-tracked only) |
| [Home Manager](https://github.com/nix-community/home-manager) | User-level config |
| [nix-community/disko](https://github.com/nix-community/disko) | Declarative disk partitioning |
| [numtide/nixos-facter](https://github.com/numtide/nixos-facter) | Hardware detection |
| [NixOS/nixos-hardware](https://github.com/NixOS/nixos-hardware) | Hardware-specific tuning |
| [Noctalia family](https://noctalia.dev/) | Noctalia shell + Umbriel compositor + Noctalia Greeter — plain nixpkgs NixOS modules plus the native HM module, no flake input |
| [treefmt-nix](https://github.com/numtide/treefmt-nix) | Multi-language formatting and static linting (alejandra, shfmt, shellcheck, deadnix, statix, ruff, …) |
| [rust-overlay](https://github.com/oxalica/rust-overlay) | Rust toolchain |
| [pkgs-by-name-for-flake-parts](https://github.com/drupol/pkgs-by-name-for-flake-parts) | Custom package auto-discovery |

## License

MIT
