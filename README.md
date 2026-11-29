# nix-config

Personal NixOS and Home Manager configuration built on [denful/den](https://github.com/denful/den) and [flake-parts](https://flake.parts/). Hosts and users include reusable Den aspects. This repository configures one bare-metal MECHREVO laptop, `mechrevo-nixos-noctalia`.

## Quick start

```bash
just                          # Run nix flake check, default recipe
just verify-fast              # Run static repository guard, about 30 ms, no Nix evaluation
just verify-den               # Check Den graph and overlay invariants, 2 to 3 seconds
just verify-host <host>       # Evaluate all NixOS and Home Manager assertions
just fmt [paths]              # Format files with treefmt
just lint [paths]             # Run deadnix, statix, shellcheck, and ruff-check
just fmt-check                # Fail if treefmt reports any formatting or lint diff
just check-all                # Run fmt-check and nix flake check
just os-build .#<host>        # Build the NixOS system with nh without activating
just os-switch .#<host> --ask # Build and activate the NixOS system with nh
just diff <host>              # Build the system and run nvd diff against /run/current-system
just build-vm <host>          # Build a QEMU VM runner at /tmp/result-<host>/
just up all                   # Update all flake inputs and auto-updatable local packages
just up <name>...             # Update specific flake inputs or local packages by name
just outdated                 # Check which flake inputs have newer upstream revisions
just write-flake              # Regenerate flake.nix from flake-file.inputs
just help                     # Print all just recipes
```

On a machine without `just` or `nh`, prefix commands with `nix shell nixpkgs#just nixpkgs#nh -c 'just ...'`.

[denful/flake-file](https://github.com/denful/flake-file) generates `flake.nix` from `flake-file.inputs` declarations across `modules/`. Declare framework inputs in `modules/flake-parts/flake-file.nix` and consumer inputs in the module that imports them. After changing any `flake-file.*` option, run `just write-flake`. See `docs/flake-file.md` for regeneration details.

## Hosts

| Host | Machine | Platform | Desktop |
| --- | --- | --- | --- |
| `mechrevo-nixos-noctalia` | MECHREVO bare-metal laptop | `x86_64-linux` | Umbriel, Noctalia shell, and Noctalia Greeter |

## Architecture

Den separates **entities**, such as `host`, `user`, and `home`, from **aspects**. An aspect is a Nix attribute set that defines modules for one or more classes, such as `nixos`, `homeManager`, or `user`. Each host declares its entity and generated aspect as `den.aspects.<host>` in `modules/hosts/<host>/default.nix`. `CONTEXT.md` defines canonical terminology and file placement rules.

### Key rules

| Rule | Reason |
| --- | --- |
| Limit `den.default` to framework defaults | `den.default` sets `stateVersion`, `allowUnfree`, `overlays.default`, `define-user`, and `hostname`. Hosts choose their own desktop route, and users opt into `host-aspects`. |
| Include route glue explicitly | Hosts include `lossilk.desktop._.umbriel-noctalia-desktop`. This glue aspect is an ordinary Den aspect that configures autostart, IPC keybinds, and theming overrides for Umbriel, Noctalia shell, and Noctalia Greeter. |
| Keep one concern per aspect | Small coreutils replacements such as `bat`, `eza`, `fd`, and `ripgrep` share `modules/cli/utils.nix`. Tools with custom configuration such as `fzf` and `zoxide` get separate files. |
| Separate host scope from user scope | Cross-host user tools belong in `modules/users/loss.nix`. Aspects that define `nixos` options belong in the host's `includes`, and `host-aspects` projects their `homeManager` and `user` classes to `loss`. |

### Batteries and providers

| Mechanism | Declared in | Effect |
| --- | --- | --- |
| `den.batteries.define-user` | `den.default` | Creates OS user definitions from declared user entities. |
| `den.batteries.hostname` | `den.default` | Sets `networking.hostName` from the host entity name. |
| `den.batteries.host-aspects` | `den.aspects.loss` | Projects `homeManager` and `user` classes from the current host's aspect tree to `loss`. |
| `den.batteries.insecure` | `lossilk.security._.bitwarden` | Permits specific insecure package versions required by that aspect. |
| `den.provides.primary-user` | `den.aspects.loss` | Adds `loss` to the `wheel` and `networkmanager` groups. |
| `den.provides.user-shell "fish"` | `lossilk.cli._.shell._.fish` | Sets `fish` as the login shell and enables it. |

## Validation

This repository has no devshell and installs no git hooks. Run the cheapest check that matches your change.

| Check | Command | What it verifies |
| --- | --- | --- |
| Static guard, about 30 ms | `just verify-fast` | Runs `scripts/repo-guard.py` to catch untracked `.nix` or `source.json` files, invalid `source.json` metadata, empty hashes, and disallowed options. |
| Den invariants, 2 to 3 seconds | `just verify-den` | Builds `checks.x86_64-linux.den-invariants` to check user-scope `nixos` leaks, duplicate mixed aspects, host entity key leaks, host registration, and `overlays.default.local`. |
| Host assertions, 4 to 7 seconds | `just verify-host <host>` | Evaluates all NixOS and Home Manager `assertions` for `<host>` and checks Umbriel `spawn` keybind targets. |
| Formatting and lint | `just fmt`, `just lint`, `just fmt-check` | Runs `treefmt` formatters and linters: `alejandra`, `deadnix`, `statix`, `shfmt`, `shellcheck`, `ruff`, `just`, `yamlfmt`, `jsonfmt`, and `biome`. |
| Full flake check | `just check` or `just check-all` | Runs `nix flake check`, which executes `checks.treefmt`, `checks.den-invariants`, `checks.check-flake-file`, and `deploy-rs` checks. |

`justfile` wraps `nix`, `nh`, `treefmt`, `nvd`, `nix-tree`, and local scripts. Build and check recipes pipe output through `nix-output-monitor` when stdout is a tty. Set `NO_NOM=1` or redirect stdout to get plain Nix output.

## Repository layout

`import-tree` auto-imports git-tracked `.nix` files under `modules/` and ignores paths whose names start with `_`. Most directories under `modules/` are category directories for discovery, not namespace boundaries.

```text
nix-config/
├── flake.nix                Generated by denful/flake-file, do not edit by hand
├── flake.lock               Pinned flake input revisions
├── justfile                 Handwritten task runner recipes
├── AGENTS.md                Invariants and workflow rules for coding agents
├── CONTEXT.md               Canonical Den terminology and placement rules
├── docs/                    Reference notes: flake-file.md and agent-harnesses.md
├── pkgs/
│   ├── by-name/             Local packages exposed as pkgs.local.<name>
│   └── lib/                 Shared builders: fetchGitHubRelease.nix and mkMyGoApp.nix
├── scripts/                 Helper scripts called by justfile: repo-guard.py, up-pkgs.py, flake-outdated.sh, gh-auth-env.sh, and nixdaemon-proxy.sh
└── modules/
    ├── den/                 Den setup, lossilk namespace, and den.schema.host interfaces for displays and GPU
    ├── flake-parts/         flake-file.nix, nixpkgs.nix, formatter.nix, checks.nix, deploy.nix, and mechrevo-installer.nix
    ├── hosts/               Per-host specs, generated aspects, disko layouts, and facter reports
    ├── users/               Per-user generated aspects, centered on loss.nix
    ├── system/              Base OS aspects: audio, boot, filesystems, home-manager, nix-ld, peripherals, power-mgmt, and xdg
    ├── nix/                 Nix daemon settings, binary cache priorities, and nh cleanup
    ├── networking/          NetworkManager, SSH, Tailscale, WireGuard, Clash Verge, and CLI tools
    ├── cli/                 Shell selection for fish and zsh, starship, atuin, fzf, zoxide, and CLI utilities
    ├── dev/                 Git, Jujutsu, languages, editors, and workflow tools
    ├── desktop/             Umbriel, Noctalia shell, Noctalia Greeter, glue aspect, apps, browsers, terminals, input, and theming
    ├── ai/                  CLI agents, Eta, and Paseo
    ├── gaming/              Gaming tiers: lossilk.gaming._.min and lossilk.gaming._.max
    ├── hacking/             Security testing tools and Wireshark setup
    ├── security/            Polkit, PAM limits, sops-nix, and Bitwarden
    └── virt/                Podman and Arion
```

## Install

### Offline installer ISO

Build an offline installer ISO for `mechrevo-nixos-noctalia` that embeds the target system closure and repository source:

```bash
nix build .#mechrevo-installer-iso
```

Write the ISO to a USB drive, boot from it, and run `mechrevo-install`. The script prompts for confirmation and the LUKS passphrase before it partitions the root disk with `disko` and installs offline.

### Manual install from a NixOS live ISO

Read `modules/hosts/<host>/_disko.nix` before running `disko`. The current layout targets a specific NVMe device ID and repartitions the root disk with LUKS and Btrfs.

```bash
# 1. Connect to the network if needed
sudo ip link set wlan0 up
wpa_supplicant -B -i wlan0 -c <(wpa_passphrase "SSID" "password")

# 2. Clone the repository and review modules/hosts/<host>/_disko.nix
git clone https://github.com/losslauralin/nix-config.git
cd nix-config
sudo nix run github:nix-community/disko -- \
  --mode disko modules/hosts/<host>/_disko.nix

# 3. Run an optional hardware probe for driver detection
sudo nixos-facter -o modules/hosts/<host>/facter.json

# 4. Install and reboot
sudo nixos-install --flake .#<host>
reboot

# 5. Deploy subsequent updates
just os-switch .#<host> --ask
```

Track new host files with `git add` before evaluation, because `import-tree` ignores untracked files.

### VM testing

```bash
just build-vm <host>
just test-vm <host>
```

`just build-vm <host>` builds `system.build.vm` into `/tmp/result-<host>/`, and `just test-vm <host>` builds and boots it.

## Technology stack

| Technology | Role |
| --- | --- |
| [denful/den](https://github.com/denful/den) | Composes NixOS, Home Manager, and user modules as entities and aspects. |
| [flake-parts](https://flake.parts/) | Organizes flake outputs into modules. |
| [denful/flake-file](https://github.com/denful/flake-file) | Generates `flake.nix` from `flake-file.inputs` declarations. |
| [import-tree](https://github.com/vic/import-tree) | Auto-imports git-tracked `.nix` files under `modules/`. |
| [Home Manager](https://github.com/nix-community/home-manager) | Manages user-level packages and dotfiles. |
| [Noctalia family](https://noctalia.dev/) | Provides Umbriel and Luciole from upstream flake inputs, and Noctalia shell and Noctalia Greeter from native nixpkgs and Home Manager modules. |
| [catppuccin/nix](https://github.com/catppuccin/nix) | Applies Catppuccin theming across NixOS and Home Manager. |
| [nix-community/disko](https://github.com/nix-community/disko) | Declares disk partition and filesystem layouts. |
| [numtide/nixos-facter](https://github.com/numtide/nixos-facter) | Generates hardware detection reports for NixOS. |
| [NixOS/nixos-hardware](https://github.com/NixOS/nixos-hardware) | Supplies hardware-specific NixOS tuning modules. |
| [sops-nix](https://github.com/Mic92/sops-nix) | Decrypts age-encrypted secrets with the SSH host key. |
| [deploy-rs](https://github.com/serokell/deploy-rs) | Defines remote deployment profiles and validates them in flake checks. |
| [treefmt-nix](https://github.com/numtide/treefmt-nix) | Runs multi-language formatters and static linters. |
| [pkgs-by-name-for-flake-parts](https://github.com/drupol/pkgs-by-name-for-flake-parts) | Auto-discovers local packages under `pkgs/by-name/`. |

## License

MIT
