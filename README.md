# nix-config

Personal NixOS and Home Manager configuration built on [denful/den](https://github.com/denful/den) and [flake-parts](https://flake.parts/) for `mechrevo-nixos-noctalia` (`x86_64-linux`, Umbriel + Noctalia).

## Quick start

Run `just help` for all recipes. Common commands:

```bash
just verify-fast              # Static guard + unit tests (milliseconds, no Nix eval)
just verify-den               # Den graph, overlay, and local pkg metadata invariants
just verify-host <host>       # Evaluate NixOS and Home Manager assertions
just fmt [paths]              # Format with treefmt
just lint [paths]             # Run deadnix, statix, shellcheck, ruff-check
just check-all                # verify-fast + fmt-check + nix flake check
just os-build .#<host>        # Build system closure without activating
just os-switch .#<host> --ask # Build and activate system
just up <name>...             # Update flake inputs or auto-updatable pkgs/by-name/*
just write-flake              # Regenerate flake.nix from flake-file.inputs
```

On a machine without `just` or `nh`, prefix commands with `nix shell nixpkgs#just nixpkgs#nh -c 'just ...'`.

## Install

```bash
nix build .#mechrevo-installer-iso
```

Or manually from a NixOS live ISO (review `modules/hosts/<host>/_disko.nix` first):

```bash
jj git clone https://github.com/losslauralin/nix-config.git
cd nix-config
sudo nix run github:nix-community/disko -- --mode disko modules/hosts/<host>/_disko.nix
sudo nixos-facter -o modules/hosts/<host>/facter.json
jj --no-pager st
sudo nixos-install --flake .#<host>
```

## License

MIT
