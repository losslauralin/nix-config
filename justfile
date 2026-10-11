set shell := ["bash", "-c"]

# Default recipe
default: check

# List available recipes
[group('common')]
help:
    just -l

# 切之前把 rime-wanxiang 那个滚动 asset 的 hash 就地重打, 不再预检: 上游重传 gram 只
# 意味着仓库里的 hash 过期, 不是错误, 拦下来只会挡住一次本来能成功的切换。重打走 gh
# API 的 asset digest 字段, 不下载 —— 不重打的话要等构建时才发现 hash 不对, 那时 398 MB
# 已经下完。切前顺带提醒 flake inputs 有没有新版 (UPDATE_CHECK=0 跳过)。
# NH NixOS switch workflow [args]  (e.g. just os-switch .#mechrevo-nixos-noctalia --ask)
[group('nix')]
os-switch *args:
    #!/usr/bin/env bash
    set -euo pipefail

    ./scripts/rime-wanxiang-pins.sh --write \
      || echo "warning: rime-wanxiang hash 未重打 (见上), 继续切换" >&2

    if [[ ${UPDATE_CHECK:-1} == 1 ]]; then
      ./scripts/flake-outdated.sh \
        || echo "warning: 可用更新检查出错, 继续切换" >&2
    fi

    exec nh os switch {{ args }}

# NH NixOS build workflow [args]
[group('nix')]
os-build *args:
    nh os build {{ args }}

# Generic nix build wrapped with nom progress (NO_NOM=1 or non-tty disables).
[group('nix')]
build *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      exec nix build {{ args }}
    fi
    if nom_cmd=$(command -v nom 2>/dev/null); then
      nix build --log-format internal-json -v {{ args }} |& "$nom_cmd" --json
    else
      nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
      nix build --log-format internal-json -v {{ args }} |& "$nom_out/bin/nom" --json
    fi

# nix build <host>'s VM image to /tmp/result-<host>/  (e.g. just build-vm mechrevo-nixos-noctalia)
# Wrapped with nom (NO_NOM=1 or non-tty disables).
[group('nix')]
build-vm host *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      exec nix build .#nixosConfigurations.{{ host }}.config.system.build.vm \
        -o /tmp/result-{{ host }} {{ args }}
    fi
    if nom_cmd=$(command -v nom 2>/dev/null); then
      nix build --log-format internal-json -v \
        .#nixosConfigurations.{{ host }}.config.system.build.vm \
        -o /tmp/result-{{ host }} {{ args }} |& "$nom_cmd" --json
    else
      nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
      PATH="$nom_out/bin:$PATH" \
        nix build --log-format internal-json -v \
          .#nixosConfigurations.{{ host }}.config.system.build.vm \
          -o /tmp/result-{{ host }} {{ args }} |& "$nom_out/bin/nom" --json
    fi

# nix flake check — runs through nom by default for nicer build progress.
# Falls back to plain output when stdout is not a tty (CI, pipes) or NO_NOM=1.
[group('nix')]
check *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      exec nix flake check {{ args }}
    fi
    if nom_cmd=$(command -v nom 2>/dev/null); then
      nix flake check --log-format internal-json -v {{ args }} |& "$nom_cmd" --json
    else
      nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
      nix flake check --log-format internal-json -v {{ args }} |& "$nom_out/bin/nom" --json
    fi

# Generic nix build with --no-link, wrapped with nom progress (NO_NOM=1 or non-tty disables).
# Example: just nb .#nixosConfigurations.mechrevo-nixos-noctalia.config.system.build.toplevel
[group('nix')]
nb *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      exec nix build --no-link {{ args }}
    fi
    if nom_cmd=$(command -v nom 2>/dev/null); then
      nix build --no-link --log-format internal-json -v {{ args }} |& "$nom_cmd" --json
    else
      nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
      nix build --no-link --log-format internal-json -v {{ args }} |& "$nom_out/bin/nom" --json
    fi

# build-vm <host> 后 boot
[group('nix')]
test-vm host: (build-vm host) (run-vm host)

# Format only (alejandra, shfmt, rustfmt, black, gofmt, biome, yamlfmt, jsonfmt, etc.)
# Skips linters (deadnix, statix, shellcheck, ruff-check)
[group('common')]
fmt *args:
    nix fmt -- --formatters alejandra,shfmt,rustfmt,black,ruff-format,gofmt,gofumpt,biome,just,yamlfmt,jsonfmt {{ args }}

# Lint only (deadnix, statix, shellcheck, ruff-check)
# Exits non-zero on findings
[group('common')]
lint *args:
    nix fmt -- --fail-on-change --formatters deadnix,statix,shellcheck,ruff-check {{ args }}

# boot /tmp/result-<host>/bin/run-<host>-vm (build first: `just build-vm <host>`)
[group('nix')]
run-vm host *args:
    #!/usr/bin/env bash
    set -euo pipefail
    runner=/tmp/result-{{ host }}/bin/run-{{ host }}-vm
    [[ -x $runner ]] || { echo "missing $runner — run: just build-vm {{ host }}" >&2; exit 1; }
    exec "$runner" {{ args }}

# 更新 flake inputs, 再更新本地包 (pkgs/by-name 里带 passthru.updateScript 的) [args]
[group('nix')]
update *args:
    #!/usr/bin/env bash
    set -euo pipefail

    nix flake update {{ args }}

    # 本地包不是 flake input: 能被 nix-update 推进的只有声明了 updateScript 的包。
    # 问 nix 而不是 grep 包文件 —— pkgs/by-name/rime-wanxiang/package.nix 的注释里
    # 就写着 "passthru.updateScript" (那条说的正是故意不写), 而 aghub 把赋值放在
    # passthru 块里, grep 两种写法都会认错。
    mapfile -t local_pkgs < <(
      nix eval --json --impure .#packages \
        --apply 'p: builtins.filter (n: p.${builtins.currentSystem}.${n} ? updateScript) (builtins.attrNames p.${builtins.currentSystem})' \
      | jq -r '.[]'
    )

    for pkg in "${local_pkgs[@]}"; do
      nix-update --flake "$pkg"
    done

    git diff --stat -- pkgs/by-name

# Update all flake inputs and commit the lockfile
[group('nix')]
up *args:
    nix flake update --commit-lock-file {{ args }}

# Update one flake input and commit the lockfile
[group('nix')]
upp input:
    nix flake update {{ input }} --commit-lock-file

# Update common Nixpkgs inputs when this flake defines them
[group('nix')]
up-nix:
    nix flake update --commit-lock-file nixpkgs

# Override nixpkgs to a specific commit hash and commit the lockfile
[group('nix')]
override-pkgs hash:
    nix flake update --commit-lock-file nixpkgs --override-input nixpkgs github:NixOS/nixpkgs/{{ hash }}

# 列出 flake inputs 里相对上游有新版的项目 (只读, 不写 flake.lock; 需联网)
[group('nix')]
outdated:
    ./scripts/flake-outdated.sh

# 检查 rime-wanxiang 两个上游 asset 的 hash 是否还对得上（不下载任何东西）
# 第二个源是原地重传的滚动 asset, 上游一改仓库里的 hash 就烂, 而 nix 只会在构建时发现
[group('nix')]
wanxiang-check:
    ./scripts/rime-wanxiang-pins.sh

# 同上, 但把 package.nix 里过期的 hash 直接改掉
[group('nix')]
wanxiang-repin:
    ./scripts/rime-wanxiang-pins.sh --write

# 升 rime-wanxiang 到上游 latest: version + 两个 hash 一次改完
[group('nix')]
wanxiang-update:
    ./scripts/rime-wanxiang-pins.sh --update

# NH store/profile cleanup workflow. Default subcommand: all.
[group('nix')]
store-clean *args="all":
    nh clean {{ args }}

# List all generations of the system profile
[group('nix')]
history:
    nix profile history --profile /nix/var/nix/profiles/system

# Drop generations and gcroots older than seven days, then collect unreachable store paths
[group('nix')]
gc:
    nh clean all --keep-since 7d

# Show all automatic gc roots in the nix store
[group('nix')]
gcroot:
    ls -al /nix/var/nix/gcroots/auto/

# Verify all nix store entries
[group('nix')]
verify-store:
    nix store verify --all

# Repair nix store objects
[group('nix')]
repair-store *paths:
    nix store repair {{ paths }}

# Check formatting (exits non-zero if unformatted)
[group('common')]
fmt-check:
    nix fmt -- --fail-on-change

# Run all checks: formatting + flake check
[group('common')]
check-all: fmt-check check

# ─── Change-impact tools ──────────────────────────────────────────────────
# Build <host>'s system and diff against the currently running system.
# Useful before `just os-switch` to preview package/version changes.
# Build step wrapped with nom; nvd diff prints itself afterwards.
# Example: just diff mechrevo-nixos-noctalia
[group('nix')]
diff host *args:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Building .#nixosConfigurations.{{ host }}.config.system.build.toplevel ..."
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      nix build .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
        --out-link /tmp/result-diff-{{ host }} {{ args }}
    else
      if nom_cmd=$(command -v nom 2>/dev/null); then
        nix build --log-format internal-json -v \
          .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
          --out-link /tmp/result-diff-{{ host }} {{ args }} |& "$nom_cmd" --json
      else
        nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
        nix build --log-format internal-json -v \
          .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
          --out-link /tmp/result-diff-{{ host }} {{ args }} |& "$nom_out/bin/nom" --json
      fi
    fi
    if command -v nvd >/dev/null; then
      nvd diff /run/current-system /tmp/result-diff-{{ host }}
    else
      nix run nixpkgs#nvd -- diff /run/current-system /tmp/result-diff-{{ host }}
    fi

# Diff <host>'s system between a git ref and the current working tree.
# Useful for "what did I change since <ref>". Both build steps go through nom.
# Example: just diff-revs mechrevo-nixos-noctalia HEAD~5
[group('nix')]
diff-revs host ref:
    #!/usr/bin/env bash
    set -euo pipefail
    base_ref=$(git rev-parse {{ ref }})
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      nix build .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
        --out-link /tmp/result-{{ host }}-now
      nix build "git+file://$PWD?rev=$base_ref#nixosConfigurations.{{ host }}.config.system.build.toplevel" \
        --out-link /tmp/result-{{ host }}-base
    else
      if nom_cmd=$(command -v nom 2>/dev/null); then
        nix build --log-format internal-json -v \
          .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
          --out-link /tmp/result-{{ host }}-now |& "$nom_cmd" --json
        nix build --log-format internal-json -v \
          "git+file://$PWD?rev=$base_ref#nixosConfigurations.{{ host }}.config.system.build.toplevel" \
          --out-link /tmp/result-{{ host }}-base |& "$nom_cmd" --json
      else
        nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
        nix build --log-format internal-json -v \
          .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
          --out-link /tmp/result-{{ host }}-now |& "$nom_out/bin/nom" --json
        nix build --log-format internal-json -v \
          "git+file://$PWD?rev=$base_ref#nixosConfigurations.{{ host }}.config.system.build.toplevel" \
          --out-link /tmp/result-{{ host }}-base |& "$nom_out/bin/nom" --json
      fi
    fi
    if command -v nvd >/dev/null; then
      nvd diff /tmp/result-{{ host }}-base /tmp/result-{{ host }}-now
    else
      nix run nixpkgs#nvd -- diff /tmp/result-{{ host }}-base /tmp/result-{{ host }}-now
    fi

# Why does <host>'s system depend on <attr>? <attr> is any installable or store path.
# Example: just why mechrevo-nixos-noctalia /nix/store/...-firefox-...
[group('nix')]
why host attr:
    nix why-depends .#nixosConfigurations.{{ host }}.config.system.build.toplevel {{ attr }}

# Top 20 contributors to <host>'s system closure size.
[group('nix')]
closure host:
    nix path-info -rsSh .#nixosConfigurations.{{ host }}.config.system.build.toplevel \
      | sort -hk2 | tail -20

# Interactive dependency-tree explorer for <host>'s system closure.
[group('nix')]
tree host:
    #!/usr/bin/env bash
    set -euo pipefail
    if command -v nix-tree >/dev/null; then
      nix-tree .#nixosConfigurations.{{ host }}.config.system.build.toplevel
    else
      nix run nixpkgs#nix-tree -- .#nixosConfigurations.{{ host }}.config.system.build.toplevel
    fi

# Interactive nix repl with this flake loaded
[group('nix')]
repl *args:
    nix repl . {{ args }}

# List available disk image variants for a host  (e.g. just list-image-variants mechrevo-nixos-noctalia)
[group('nix')]
list-image-variants host:
    #!/usr/bin/env bash
    set -euo pipefail
    if command -v jq >/dev/null; then
      nix eval .#nixosConfigurations.{{ host }}.config.system.build.images --apply 'builtins.attrNames' --json 2>/dev/null | jq -r '.[]'
    else
      nix eval .#nixosConfigurations.{{ host }}.config.system.build.images --apply 'builtins.attrNames' --json 2>/dev/null | nix run nixpkgs#jq -- -r '.[]'
    fi

# Build a platform-specific disk image. Requires explicit host AND variant — no defaults.
# Usage: just build-image <host> <variant> [extra nixos-rebuild flags]
# Example: just build-image mechrevo-nixos-noctalia amazon
# WARNING: images can be multiple GB. Run `just list-image-variants <host>` first.
# Wrapped with nom in passthrough mode (nixos-rebuild doesn't speak internal-json).
[group('nix')]
build-image host variant *args:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "============================================"
    echo " Building {{ variant }} disk image for {{ host }}"
    echo " Target: nixos-rebuild build-image --flake .#{{ host }} --image-variant {{ variant }}"
    echo "============================================"
    if [ -n "${NO_NOM:-}" ] || [ ! -t 1 ]; then
      exec nixos-rebuild build-image --flake .#{{ host }} --image-variant {{ variant }} {{ args }}
    fi
    if nom_cmd=$(command -v nom 2>/dev/null); then
      nixos-rebuild build-image --flake .#{{ host }} --image-variant {{ variant }} {{ args }} |& "$nom_cmd"
    else
      nom_out=$(nix build --no-link --print-out-paths nixpkgs#nix-output-monitor)
      nixos-rebuild build-image --flake .#{{ host }} --image-variant {{ variant }} {{ args }} |& "$nom_out/bin/nom"
    fi

# Benchmark eval speed: HEAD vs base branch (requires hyperfine)
# Note: NOT wrapped with nom — pure evaluation, and nom would skew timings.
[group('nix')]
bench base="refs/remotes/origin/master" *args:
    hyperfine -w 2 {{ args }} \
      -n head "nix eval .#nixosConfigurations --apply 'builtins.attrNames' 2>&1 | tail -1" \
      -n base "nix eval --override-input self git+file://$PWD?rev=$$(git rev-parse {{ base }}) .#nixosConfigurations --apply 'builtins.attrNames' 2>&1 | tail -1"

# Print PATH entries one per line
[group('common')]
path:
    printf '%s\n' "$PATH" | tr ':' '\n'

# Trace files accessed by an application, excluding noisy virtual/store paths
[group('common')]
trace-access app *args:
    strace -f -t -e trace=file {{ app }} {{ args }} 2>&1 >/dev/null | grep -Ev '(/nix/store|/newroot|/proc)' | grep -oE '"/[^"]+"' | tr -d '"' | sort -u

# Print a process environment, one variable per line
[group('common')]
[linux]
penvof pid:
    sudo tr '\0' '\n' < /proc/{{ pid }}/environ

# List inactive systemd units
[group('services')]
[linux]
list-inactive:
    systemctl list-units --all --state=inactive

# List failed systemd units
[group('services')]
[linux]
list-failed:
    systemctl list-units --all --state=failed

# List systemd-* units
[group('services')]
[linux]
list-systemd:
    systemctl list-units 'systemd-*'

# Remove all reflog entries and prune unreachable objects
[group('git')]
ggc:
    git reflog expire --expire-unreachable=now --all
    git gc --prune=now

# Amend the last commit without changing the commit message
[group('git')]
game:
    git commit --amend -a --no-edit

# GitHub CLI login for github.com using SSH git protocol
[group('github')]
gh-login:
    gh auth login -h github.com --skip-ssh-key --git-protocol ssh
