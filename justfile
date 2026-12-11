set shell := ["bash", "-c"]

# Default recipe
default: check

# List available recipes
[group('common')]
help:
    just -l

# 这里不检查 flake inputs 更新，该功能由 just outdated 负责。
# flake-outdated.sh 会对每个 input 执行一次 nix flake update，github: 来源的请求都会访问 GitHub API。
# 并发请求过多会触发限流，放在切换系统之前既耗时又不可靠。
# Example: just os-switch .#mechrevo-nixos-noctalia --ask
# Switch the NixOS configuration with nh
[group('nix')]
os-switch *args:
    nh os switch {{ args }}

# Build the NixOS configuration with nh
[group('nix')]
os-build *args:
    nh os build {{ args }}

# Run nix build through nom, disabled when NO_NOM=1 or stdout is not a tty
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

# Uses nom when stdout is a tty and NO_NOM is unset.
# Example: just build-vm mechrevo-nixos-noctalia
# Build a host VM image to /tmp/result-<host>/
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

# Falls back to plain output when NO_NOM=1 or stdout is not a tty, such as in CI or pipes.
# Run nix flake check through nom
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

# flake.nix 是生成产物，新增或修改 input 请编辑 modules/flake-parts/flake-file.nix。
# write-flake 内部用 cmp -s 比对内容，没有变化时不会写盘也不会输出日志。
# 如果忘记运行，生成文件与模块声明不一致时，just check 中的 check-flake-file 会失败。
# 从 flake-file 模块重新生成 flake.nix
[group('nix')]
write-flake:
    nix run .#write-flake

# Example: just nb .#nixosConfigurations.mechrevo-nixos-noctalia.config.system.build.toplevel
# Run nix build with --no-link through nom, disabled when NO_NOM=1 or stdout is not a tty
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

# 为指定主机执行 build-vm 并启动虚拟机
[group('nix')]
test-vm host: (build-vm host) (run-vm host)

# Skips linters including deadnix, statix, shellcheck, and ruff-check.
# Format files with treefmt formatters without running linters
[group('common')]
fmt *args:
    nix fmt -- --formatters alejandra,shfmt,rustfmt,black,ruff-format,gofmt,gofumpt,biome,just,yamlfmt,jsonfmt {{ args }}

# Exits with a nonzero status when any linter reports an issue.
# Run deadnix, statix, shellcheck, and ruff-check linters
[group('common')]
lint *args:
    nix fmt -- --fail-on-change --formatters deadnix,statix,shellcheck,ruff-check {{ args }}

# Run fast static repository guard (milliseconds, no Nix eval)
[group('common')]
verify-fast *args:
    ./scripts/repo-guard.py {{ args }}

# Run the core NixOS config verification suite (static guard + Den invariants + host assertions)
[group('nix')]
verify host="mechrevo-nixos-noctalia": verify-fast verify-den (verify-host host)

# 运行纯 Nix 的 Den 图不变量检查而不构建系统，覆盖 den #694、混合切面重复、entity 泄漏和 overlay 回归
[group('nix')]
verify-den:
    nix build --no-link .#checks.x86_64-linux.den-invariants

# 评估指定宿主的全部原生 NixOS 和 Home Manager assertions，不硬编码具体切面或程序
[group('nix')]
verify-host host:
    #!/usr/bin/env bash
    set -euo pipefail
    failed=$(nix eval --json --impure --expr '
      let
        f = builtins.getFlake (toString ./.);
        lib = f.inputs.nixpkgs.lib;
        cfg = f.nixosConfigurations."{{ host }}".config;
        sysFailed = map (a: "[nixos] ${a.message}") (builtins.filter (a: !a.assertion) cfg.assertions);
        hmFailed = lib.concatLists (
          lib.mapAttrsToList (u: ucfg:
            map (a: "[hm:${u}] ${a.message}") (builtins.filter (a: !a.assertion) (ucfg.assertions or []))
          ) (cfg.home-manager.users or {})
        );
      in sysFailed ++ hmFailed
    ')
    if [[ $failed != "[]" ]]; then
      echo "verify-host {{ host }} 断言失败:" >&2
      jq -r '.[]' <<<"$failed" >&2
      exit 1
    fi
    echo "verify-host ok ({{ host }}: NixOS + HM assertions 全部通过)"

# Boot /tmp/result-<host>/bin/run-<host>-vm after building with just build-vm
[group('nix')]
run-vm host *args:
    #!/usr/bin/env bash
    set -euo pipefail
    runner=/tmp/result-{{ host }}/bin/run-{{ host }}-vm
    [[ -x $runner ]] || { echo "missing $runner — run: just build-vm {{ host }}" >&2; exit 1; }
    exec "$runner" {{ args }}

# flake input 调用 nix flake update 更新，本地包调用 scripts/up-pkgs.py 更新。
# 自动按名称识别并更新指定的 flake input 或本地包
[group('nix')]
up *names:
    #!/usr/bin/env bash
    set -euo pipefail

    # 空参数不执行任何操作，避免误触发全部 input 更新与批量提交。全量更新需显式执行 `just up all`。
    # shebang recipe 无法直接获取 $@，这里通过模板插值恢复位置参数，无参时为 `set --` 且 $# 等于 0。
    set -- {{ names }}

    dry_run=0
    keep=()
    for a in "$@"; do
      case $a in
      --dry-run) dry_run=1 ;;
      *) keep+=("$a") ;;
      esac
    done
    set -- "${keep[@]}"

    if [[ $# == 0 ]]; then
      {
        echo "用法: just up [--dry-run] all|<名字>..."
        echo "  all        全部 flake input + 全部能被推的包"
        echo "  <名字>     flake.lock 里的 input 名, 或 pkgs/by-name/*/source.json 里的自动更新包名"
        echo "  --dry-run  只说会改什么: 不下载、不写文件、不提交"
      } >&2
      exit 1
    fi

    # GitHub API 未认证限额为每小时 60 次，执行 `up all` 会逐个查询本仓库 27 个 github input，第二遍即触发 403。
    # 这里从当前 gh 登录态读取凭据并仅作用于当前进程，同时配置 access-tokens 和 netrc 两条认证通道。
    # 原因见 helper 脚本注释，脚本导出 $gh_netrc 并在退出时删除。
    trap 'rm -f "${gh_netrc:-}"' EXIT
    . ./scripts/gh-auth-env.sh

    # 两类名单均从权威来源动态读取:
    #   - input 名单取自 flake.lock 中 root.inputs 的字符串键值，跳过 follows 数组。
    #   - 本地包名单由 scripts/up-pkgs.py 自动扫描 pkgs/by-name/*/source.json 获取，不维护外置包表。
    mapfile -t input_names < <(
      jq -r '. as $l | $l.nodes.root.inputs | to_entries[]
             | select(.value | type == "string") | .key' flake.lock
    )
    mapfile -t local_pkgs < <(./scripts/up-pkgs.py --names)

    if [[ $# == 1 && $1 == all ]]; then
      names=("${input_names[@]}" "${local_pkgs[@]}")
    elif [[ " $* " == *" all "* ]]; then
      echo "all 是通配, 不能跟具体名字一起给" >&2
      exit 1
    else
      names=("$@")
    fi

    contains() {
      local needle=$1 x
      shift
      for x in "$@"; do
        [[ $x == "$needle" ]] && return 0
      done
      return 1
    }

    inputs=()
    locals=()
    unknown=()
    for n in "${names[@]}"; do
      # 若名称同时出现在 input 名单和本地包表中，立即中止以避免歧义。
      classes=0
      contains "$n" "${input_names[@]}" && classes=$((classes + 1))
      contains "$n" "${local_pkgs[@]}" && classes=$((classes + 1))
      if ((classes > 1)); then
        echo "$n 同时属于多类名单, 拒绝猜" >&2
        exit 1
      fi

      if contains "$n" "${input_names[@]}"; then
        inputs+=("$n")
      elif contains "$n" "${local_pkgs[@]}"; then
        locals+=("$n")
      else
        unknown+=("$n")
      fi
    done

    # 遇到未知名称时立即中止，避免拼写错误被静默忽略。
    if ((${#unknown[@]})); then
      {
        echo "不认识: ${unknown[*]}"
        echo "flake input: ${input_names[*]}"
        echo "可自动更新的本地包: ${local_pkgs[*]}"
        echo "非自动更新的本地包:"
        ./scripts/up-pkgs.py --manual-info | sed 's/^/  /'
      } >&2
      exit 1
    fi

    # Batch all updates from this run into a single commit at the end.
    # Leave any source.json that was already modified before this run uncommitted in @.
    mapfile -t dirty_before < <(jj --no-pager diff --name-only -- pkgs/by-name)
    batch_paths=()
    batch_names=()

    stage_pkg() {  # Queue an updated package's source.json for the batch commit
      local name=$1 path="pkgs/by-name/$1/source.json"
      if contains "$path" "${dirty_before[@]}"; then
        echo "$path had uncommitted changes before running; leaving it uncommitted" >&2
      elif [[ -n $(jj --no-pager diff --name-only -- "$path") ]]; then
        batch_paths+=("$path")
        batch_names+=("$name")
      fi
    }

    if ((${#inputs[@]})); then
      if ((dry_run)); then
        echo "将更新 flake input: ${inputs[*]}"
      else
        nix flake update "${inputs[@]}"
        if [[ -n $(jj --no-pager diff --name-only -- flake.lock) ]]; then
          batch_paths+=(flake.lock)
          batch_names+=(flake-inputs)
        fi
      fi
    fi

    # 本地包版本和 hash 由 scripts/up-pkgs.py 通过读取 GitHub release 元数据并写回 source.json 更新，不下载安装包。
    # 版本未变的包不修改文件。原方案使用 nix-update 会下载安装包重算 hash，6 个包一轮约 595 MB，原因与 SRI 转换逻辑见脚本头部注释。
    rc_local=0
    if ((${#locals[@]})); then
      if ((dry_run)); then
        ./scripts/up-pkgs.py --dry-run "${locals[@]}" || rc_local=$?
      else
        ./scripts/up-pkgs.py "${locals[@]}" || rc_local=$?
        for p in "${locals[@]}"; do stage_pkg "$p"; done
      fi
    fi

    # One commit for everything this run changed: flake.lock plus every updated source.json.
    if ((!dry_run)) && ((${#batch_paths[@]})); then
      {
        echo "chore(up): update ${batch_names[*]}"
        echo
        echo "Batch update from a single 'just up' run:"
        for n in "${batch_names[@]}"; do echo "- $n"; done
      } | ./scripts/jj-commit.sh -- "${batch_paths[@]}"
    fi

    # Print remaining dirty paths under pkgs/by-name that were pre-existing.
    if ((!dry_run)) && [[ -n $(jj --no-pager diff --name-only -- pkgs/by-name) ]]; then
      echo "Still dirty in working copy (modified before running, not committed):" >&2
      jj --no-pager diff --summary -- pkgs/by-name >&2
    fi

    ((rc_local == 0)) || { echo "有包没推成, 见上" >&2; exit 1; }

# Update nixpkgs input and commit flake.lock with jj
[group('nix')]
up-nix:
    #!/usr/bin/env bash
    set -euo pipefail
    nix flake update nixpkgs
    if [[ -n $(jj --no-pager diff --name-only -- flake.lock) ]]; then
      jj commit -m 'chore(packages): update nixpkgs' -- flake.lock
    fi

# Override nixpkgs to a specific commit hash and commit flake.lock with jj
[group('nix')]
override-pkgs hash:
    #!/usr/bin/env bash
    set -euo pipefail
    nix flake update nixpkgs --override-input nixpkgs github:NixOS/nixpkgs/{{ hash }}
    if [[ -n $(jj --no-pager diff --name-only -- flake.lock) ]]; then
      jj commit -m "chore(packages): pin nixpkgs to {{ hash }}" -- flake.lock
    fi

# 联网列出相对上游有新版的 flake inputs，只读不修改 flake.lock
[group('nix')]
outdated:
    ./scripts/flake-outdated.sh

# 核对 rime-wanxiang 语法模型包快照的本地锁定标签、镜像最新标签，以及上游 LTS 的 hans 资产是否已进入镜像。
# 仅查询 gh API 的资产 digest，不下载文件也不修改配置，断网时仍以状态 0 退出。
# 只读核对 rime-wanxiang 语法模型包快照状态
[group('nix')]
gram:
    #!/usr/bin/env bash
    set -uo pipefail

    trap 'rm -f "${gh_netrc:-}"' EXIT
    . ./scripts/gh-auth-env.sh

    source_json=pkgs/by-name/rime-wanxiang-gram/source.json
    gram_repo=
    asset=
    pinned=
    if [[ -f $source_json ]]; then
      gram_repo=$(jq -r '.repo // empty' "$source_json")
      asset=$(jq -r '.asset // empty' "$source_json")
      pinned=$(jq -r '.tag // empty' "$source_json")
    fi
    gram_repo=${gram_repo:-OrdChaos/RIME-LMDG.snapshot}
    upstream_repo=amzxyz/rime-wanxiang-data
    asset=${asset:-wanxiang-lts-zh-hans.gram}

    if [[ -n $pinned ]]; then
      printf 'pin      %s\n' "$pinned"
    else
      printf 'pin      取不到: %s 里没有 tag\n' "$source_json"
    fi

    latest=$(gh api "repos/$gram_repo/releases?per_page=1" --jq '.[0].tag_name' 2>/dev/null) || latest=""
    if [[ -z $latest ]]; then
      printf '镜像最新 取不到: gh api repos/%s/releases 失败 (没装 gh / 没登录 / 断网)\n' "$gram_repo"
    elif [[ $latest == "$pinned" ]]; then
      printf '镜像最新 %s  (= 仓库钉的那个)\n' "$latest"
    else
      printf '镜像最新 %s  (仓库钉的是 %s, 镜像有更新的快照)\n' "$latest" "${pinned:-?}"
    fi

    digest_of() { # 查询指定仓库和标签下目标资产的 sha256 digest，查不到时输出空串
      gh api "repos/$1/releases/tags/$2" \
        --jq ".assets[] | select(.name == \"$asset\") | .digest" 2>/dev/null
    }
    upstream=$(digest_of "$upstream_repo" LTS) || upstream=""
    mirrored=""
    [[ -n $latest ]] && mirrored=$(digest_of "$gram_repo" "$latest")
    mirrored=${mirrored:-}

    if [[ -z $upstream ]]; then
      printf '上游 LTS 取不到: repos/%s/releases/tags/LTS 里没有 %s 的 digest, 无从判断\n' \
        "$upstream_repo" "$asset"
    elif [[ -z $mirrored ]]; then
      printf '未收录 取不到镜像最新快照的 digest, 上游 LTS 现在是 %s\n' "$upstream"
    elif [[ $upstream == "$mirrored" ]]; then
      printf '已收录 上游 LTS 的 hans digest 就是镜像 %s 那份 (%s)\n' "$latest" "$upstream"
    else
      printf '未收录 上游 LTS %s, 镜像 %s 是 %s: 镜像落后, 换快照要人定\n' \
        "$upstream" "$latest" "$mirrored"
    fi
    exit 0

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

# Check formatting and exit non-zero on diffs
[group('common')]
fmt-check:
    nix fmt -- --fail-on-change

# Run static guard, formatting check, and flake check
[group('common')]
check-all: verify-fast fmt-check check

# Build <host>'s system and diff it against the currently running system before os-switch.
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

# Diff <host>'s system between a jj revset and the current working copy.
# Useful for "what did I change since <rev>". Both build steps go through nom.
# Example: just diff-revs mechrevo-nixos-noctalia trunk()
[group('nix')]
diff-revs host ref:
    #!/usr/bin/env bash
    set -euo pipefail
    base_ref=$(jj --no-pager log -r '{{ ref }}' --no-graph -T 'commit_id')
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
# Example: just why mechrevo-nixos-noctalia /nix/store/...-google-chrome-...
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

# List available disk image variants for a host, for example just list-image-variants mechrevo-nixos-noctalia
[group('nix')]
list-image-variants host:
    #!/usr/bin/env bash
    set -euo pipefail
    if command -v jq >/dev/null; then
      nix eval .#nixosConfigurations.{{ host }}.config.system.build.images --apply 'builtins.attrNames' --json 2>/dev/null | jq -r '.[]'
    else
      nix eval .#nixosConfigurations.{{ host }}.config.system.build.images --apply 'builtins.attrNames' --json 2>/dev/null | nix run nixpkgs#jq -- -r '.[]'
    fi

# Build a platform-specific disk image with explicit host and variant.
# Images can be multiple GB. Run `just list-image-variants <host>` first.
# Wrapped with nom in passthrough mode because nixos-rebuild does not emit internal-json.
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

# Benchmark eval speed between working copy and a jj base revset using hyperfine.
# Skips nom so pure evaluation timings are not skewed.
[group('nix')]
bench base="trunk()" *args:
    #!/usr/bin/env bash
    set -euo pipefail
    base_ref=$(jj --no-pager log -r '{{ base }}' --no-graph -T 'commit_id')
    hyperfine -w 2 {{ args }} \
      -n head "nix eval .#nixosConfigurations --apply 'builtins.attrNames' 2>&1 | tail -1" \
      -n base "nix eval --override-input self git+file://$PWD?rev=$base_ref .#nixosConfigurations --apply 'builtins.attrNames' 2>&1 | tail -1"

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

# Commit current working copy from stdin via jj
[group('jj')]
commit *args:
    ./scripts/jj-commit.sh {{ args }}

# Run jj garbage collection for obsolete operations and objects
[group('jj')]
jj-gc:
    jj util gc --expire now

# Squash working copy (@) into parent (@-) keeping parent's commit message
[group('jj')]
squash:
    jj squash -u

# Advance nearest bookmark to @- and push to remote
[group('jj')]
push:
    jj tug
    jj git push

# GitHub CLI login for github.com using SSH git protocol
[group('github')]
gh-login:
    gh auth login -h github.com --skip-ssh-key --git-protocol ssh
