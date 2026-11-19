set shell := ["bash", "-c"]

# Default recipe
default: check

# List available recipes
[group('common')]
help:
    just -l

# 切之前跑一遍 rime-wanxiang 的 pin 维护并不拦人: 上游 zip 换了 tag、有人手改了 hash,
# 都在这里顺手纠正; 拦下来只会挡住一次本来能成功的切换。全程走 gh API 的 asset digest,
# 不下载任何文件 —— 否则要等构建时才发现 hash 不对, 那时 400 MB 已经下完。
#
# flake inputs 的更新提醒特意不在这里, 那是 `just outdated` 的事: flake-outdated.sh 要对每个
# input 各跑一次 `nix flake update`, github: 那批全落到 GitHub API 上, 并发一多就吃限流,
# 卡在切换前既慢又不可靠。
# NH NixOS switch workflow [args]  (e.g. just os-switch .#mechrevo-nixos-noctalia --ask)
[group('nix')]
os-switch *args:
    #!/usr/bin/env bash
    set -euo pipefail

    ./scripts/rime-wanxiang-pins.sh --write \
      || echo "warning: rime-wanxiang hash 未重打 (见上), 继续切换" >&2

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

# 重新生成 flake.nix。flake.nix 是产物 —— 要加/改 input 请改 modules/flake-parts/flake-file.nix。
# 内容没变就不落文件也不报错 (write-flake 内部有 cmp -s 守卫), 所以"跑了没输出"= 没变化。
# 忘了跑它的后果不是静默的: 生成物与模块不一致时, `just check` 的 check-flake-file 会红。
[group('nix')]
write-flake:
    nix run .#write-flake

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

# 更新指定的 flake input 和/或本地包, 名字自动分辨
# (input -> nix flake update, 本地包 -> nix-update, rime-wanxiang -> rime-wanxiang-pins.sh)
[group('nix')]
up *names:
    #!/usr/bin/env bash
    set -euo pipefail

    # 空参数故意什么都不做: 那等于全部 input 一起动 + 一串提交, 手滑的代价太大, 所以全量
    # 必须写成 `just up all`。
    #
    # 参数只从插值来: shebang recipe 拿不到 $@ (just 不传位置参数), 所以先把它还原成位置
    # 参数, 后面按名字分发才写得了。`just up` 无参时这行就是 `set --`, $# 还是 0。
    set -- {{ names }}

    if [[ $# == 0 ]]; then
      {
        echo "用法: just up all|<名字>..."
        echo "  all      全部 flake input + 全部能被 up 推的包"
        echo "  <名字>   flake.lock 里的 input 名, 或 pkgs/by-name 里能被 up 推的包"
      } >&2
      exit 1
    fi

    # GitHub API 未认证只有 60 次/小时, 而 `up all` 要对每个 github: input 各问一次
    # api.github.com (解析那个 input 的 HEAD), 这台机器 27 个 input 就逼近上限 —— 跑第二遍
    # 全 403。凭据从 gh 的登录态现取 (不落盘、不进仓库, 只在这个进程里), 两条通道都补上:
    # github/gitlab fetcher 认 access-tokens, 而 flake input 里 type="file" 那种只认 netrc。
    # 详见那个 helper 的注释; 它导出 $gh_netrc, 用完在这里删。
    trap 'rm -f "${gh_netrc:-}"' EXIT
    . ./scripts/gh-auth-env.sh

    # 三类名单都问机器, 不靠前缀约定:
    #   - input 取自 flake.lock 里 root inputs 的键 (跳过 follows 那种数组值);
    #   - 本地包问 nix 有没有 updateScript, 别 grep 包文件:
    #     pkgs/by-name/rime-wanxiang/package.nix 的注释里就写着 "passthru.updateScript" (那条
    #     说的正是故意不写), 而有的包把赋值藏在 passthru 块里, grep 两种写法都会认错;
    #   - rime-wanxiang 是唯一的第三类, 只能写死在这: gram 源钉的是快照 tag
    #     (YYYYmmddHHMMSS, 上游每换一次内容就多一个), 不是 nix-update 认的版本号, 而且
    #     两个源都挂在 srcs 里而 nix-update 只读 src —— 推不动。升级路径是
    #     scripts/rime-wanxiang-pins.sh, 走 gh 的 asset digest, 不下载那 400 MB。正因为
    #     如此它故意不写 updateScript, 上面那条问不出来。
    mapfile -t input_names < <(
      jq -r '. as $l | $l.nodes.root.inputs | to_entries[]
             | select(.value | type == "string") | .key' flake.lock
    )
    mapfile -t local_pkgs < <(
      nix eval --json --impure .#packages \
        --apply 'p: builtins.filter (n: p.${builtins.currentSystem}.${n} ? updateScript) (builtins.attrNames p.${builtins.currentSystem})' \
      | jq -r '.[]'
    )
    special_pkgs=(rime-wanxiang)

    if [[ $# == 1 && $1 == all ]]; then
      names=("${input_names[@]}" "${local_pkgs[@]}" "${special_pkgs[@]}")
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
    specials=()
    unknown=()
    for n in "${names[@]}"; do
      # 一个名字同时落进两类 = 怎么推都有一半是猜的, 直接停。现在不该发生 (rime-wanxiang
      # 故意没有 updateScript, 进不了 local_pkgs), 哪天有人给它补上就会撞到这里。
      classes=0
      contains "$n" "${input_names[@]}" && classes=$((classes + 1))
      contains "$n" "${local_pkgs[@]}" && classes=$((classes + 1))
      contains "$n" "${special_pkgs[@]}" && classes=$((classes + 1))
      if ((classes > 1)); then
        echo "$n 同时属于多类名单, 拒绝猜" >&2
        exit 1
      fi

      if contains "$n" "${input_names[@]}"; then
        inputs+=("$n")
      elif contains "$n" "${local_pkgs[@]}"; then
        locals+=("$n")
      elif contains "$n" "${special_pkgs[@]}"; then
        specials+=("$n")
      else
        unknown+=("$n")
      fi
    done

    # 不认识的直接停, 后面一步都不做 —— 打错字不能变成"什么都没发生"。
    if ((${#unknown[@]})); then
      {
        echo "不认识: ${unknown[*]}"
        echo "flake input: ${input_names[*]}"
        echo "能被 up 推的包: ${local_pkgs[*]} ${special_pkgs[*]}"
        echo "gf / piliplus 故意不接 nix-update (src 不可插值 / 绑死具体 commit), 只能手改 rev"
      } >&2
      exit 1
    fi

    # up 跑完不该留脏东西: flake.lock 一个提交, 每个被推的包各一个提交 —— 分类提交,
    # 不是全塞进一个。
    #
    # 例外是**开跑前就脏**的包文件: git 是按文件提交的, 提交一个本来就带在途改动的
    # package.nix 会把那些改动一起卷进去, 所以只留在工作区并打印 (末尾那条 status 就是
    # 给它们留的)。
    mapfile -t dirty_before < <(git status --porcelain -- pkgs/by-name | cut -c4-)

    commit_pkg() {  # <包名>, 路径按 by-name 约定推出来
      local name=$1 path="pkgs/by-name/$1/package.nix"
      if contains "$path" "${dirty_before[@]}"; then
        echo "$path 开跑前就有未提交改动, 不替它提交" >&2
      elif ! git diff --quiet -- "$path"; then
        git commit -m "chore($name): update" -- "$path"
      fi
    }

    if ((${#inputs[@]})); then
      nix flake update "${inputs[@]}"

      if ! git diff --quiet -- flake.lock; then
        git commit -m 'chore(packages): update flake inputs' -- flake.lock
      fi
    fi

    # nix-update 拿 cwd 当 flake: 它自己跑 `nix flake metadata` 得到 `flakeImportPath`,
    # 再把这个路径交给 `builtins.getFlake`。卡点在 dirty 的 git 树 —— metadata 只报出
    # `…-source` 的哈希, **不把树拷进 store**, 于是那次 eval 断在
    # "opening file /nix/store/…-source: No such file or directory"。而它每写一个 hash
    # 就把树又改脏一次, 所以一次 `nix-update` 只能走完一个 hash, 得靠 `nix flake archive`
    # + 多轮 `--version=skip` 兜 —— 每轮都在赌 archive 的树和下次 eval 要的是同一份。
    #
    # 对策: 把 git 跟踪的文件 (工作区内容) 摊进一个**不带 .git** 的临时目录, 在那里跑。
    # 非 git 的 path flake 每次 `nix flake metadata` 都必定把当前内容拷进 store 并落盘,
    # 所以每次内部 eval 都有真实路径可打开, 一轮走完版本号和全部 hash; 第二遍
    # `--version=skip` 只是复算一遍确认收敛, 它还失败才算这个包推不动。
    #
    # 要改的文件按 `importPath`(=临时目录) 定位, 所以 nix-update 改的是副本; 只有真正
    # 变了的才搬回工作区, 没变一个字节都不动 (后面的 commit_pkg 靠 git diff 判断)。
    update_pkg() { # <包名>
      local name=$1 tmp f rc=0
      local -a vflag=()
      # 上游只发预发布 tag 的包: `--version` 默认是 stable, rc/beta 会被整批过滤掉,
      # 一个候选不剩就抛 VersionError —— 版本因此永远推不动, 红字只是噪音。这里按包给偏好。
      # 注意它判断的是**上游候选集**, 跟本地当前版本是否已经相同无关。
      case "$name" in
        axonhub-desktop) vflag=(--version=unstable) ;;
      esac
      tmp=$(mktemp -d)
      git ls-files -z | tar --null -T - -cf - | tar -xf - -C "$tmp"
      # 版本轮: 上游没有可取的版本时这里就失败, 不该因此放弃后面的 hash。
      ( cd "$tmp" && nix-update --flake "$name" "${vflag[@]}" ) || true
      ( cd "$tmp" && nix-update --flake "$name" --version=skip ) || rc=$?
      while IFS= read -r -d '' f; do
        cmp -s "$tmp/$f" "$f" || cp --preserve=mode -- "$tmp/$f" "$f"
      done < <(git ls-files -z)
      rm -rf "$tmp"
      return "$rc"
    }

    for p in "${locals[@]}"; do
      update_pkg "$p"
      commit_pkg "$p"
    done

    for p in "${specials[@]}"; do
      case "$p" in
      rime-wanxiang) ./scripts/rime-wanxiang-pins.sh --update ;;
      esac
      commit_pkg "$p"
    done

    # 剩下的脏 = 开跑前就脏、up 没动的那些, 明说一句, 免得"up 完了工作区还有东西"看着像漏了。
    if [[ -n $(git status --porcelain -- pkgs/by-name) ]]; then
      echo "仍留在工作区 (开跑前就脏, 未提交):" >&2
      git status --short -- pkgs/by-name >&2
    fi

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

# 检查 paseo 两处版本是否一致 (只读, 不同版非 0 退出): desktop (本地预编译包) 与
# daemon (nixpkgs 的 pkgs.paseo)。两者各有各的驱动 —— desktop 靠
# `just up paseo-desktop`, daemon 靠 nixpkgs 自己走 —— 所以错位是常态, 而错位只会
# 表现为客户端/服务端协议对不上。
[group('nix')]
paseo-check:
    #!/usr/bin/env bash
    set -euo pipefail
    pair=$(nix eval --raw --impure --expr '
      let
        f = builtins.getFlake (toString ./.);
        sys = builtins.currentSystem;
      in "${f.packages.${sys}.paseo-desktop.version} ${f.inputs.nixpkgs.legacyPackages.${sys}.paseo.version}"
    ') || {
      echo "问不到两处版本: eval 失败" >&2
      exit 2
    }
    read -r desktop daemon <<<"$pair"
    if [[ $desktop == "$daemon" ]]; then
      echo "ok    paseo 同版: desktop / daemon 都是 $desktop"
      exit 0
    fi
    {
      echo "错位  desktop $desktop | daemon $daemon"
      echo "      修法: desktop 落后 → just up paseo-desktop"
      echo "            daemon 落后 → just up nixpkgs"
    } >&2
    exit 1

# 检查 rime-wanxiang 两个源的 hash 是否还对得上（不下载任何东西）
# 第二个源钉的是 OrdChaos 快照的不可变 tag, 正常不该过期: 报过期基本只有两种可能 ——
# 那个快照 release 不见了, 或者有人手改了 hash。nix 只会在构建时才发现, 且要先把文件下完。
[group('nix')]
wanxiang-check:
    ./scripts/rime-wanxiang-pins.sh

# 同上, 但把 package.nix 里过期的 hash 直接改掉
[group('nix')]
wanxiang-repin:
    ./scripts/rime-wanxiang-pins.sh --write

# 升 rime-wanxiang 到上游 latest + 最新快照: version / gramSnapshot / 两个 hash 一次改完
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
