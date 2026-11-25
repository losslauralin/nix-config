#!/usr/bin/env python3
"""仓库快速静态守卫 (毫秒级、零 Nix 求值)。

检查纯文本/Git 层面即可判定的高危静默失效:
  1. modules/ 或 pkgs/by-name/ 下未 git add 的 .nix 文件 (import-tree / pkgs-by-name 静默忽略)
  2. pkgs/by-name/* 与 scripts/up-pkgs.sh 包表 + 显式手动名单对账
  3. pkgs/by-name/*/package.nix 残留空 hash = ""
  4. pkgs/by-name/*/package.nix 仅安装 hicolor/1024x1024/apps 缺 512x512@2/apps (WARN; --strict 升 ERROR)
  5. modules/ 与 pkgs/ 中禁止的 GDK_SCALE / GDK_DPI_SCALE 与 HM clobber 高危选项

用法:
  scripts/repo-guard.py [--strict]
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

# 不通过 scripts/up-pkgs.sh 更新的本地包，各自原因见对应 package.nix 文件头。
MANUAL_PKGS = {
    "gf",
    "rime-wanxiang-gram",
}


def strip_nix_comments(text: str) -> list[tuple[int, str]]:
    return [
        (lineno, line)
        for lineno, line in enumerate(text.splitlines(), 1)
        if not line.lstrip().startswith("#")
    ]


def load_up_pkgs_table() -> set[str]:
    up_script = REPO / "scripts" / "up-pkgs.sh"
    text = up_script.read_text(encoding="utf-8", errors="replace")
    match = re.search(r"pkg_table='(.*?)'", text, re.DOTALL)
    if not match:
        return set()
    names: set[str] = set()
    for line in match.group(1).splitlines():
        line = line.strip()
        if line and "|" in line:
            names.add(line.split("|", 1)[0])
    return names


def main() -> int:
    strict = "--strict" in sys.argv[1:]
    errors: list[str] = []
    warnings: list[str] = []

    def add_error(rule: str, loc: str, msg: str) -> None:
        errors.append(f"[ERROR] ({rule}) {loc}: {msg}")

    def add_warn(rule: str, loc: str, msg: str) -> None:
        if strict:
            add_error(rule, loc, msg)
        else:
            warnings.append(f"[WARN ] ({rule}) {loc}: {msg}")

    # 检查尚未 git add 的 .nix 文件。
    untracked = subprocess.check_output(
        [
            "git",
            "-C",
            str(REPO),
            "ls-files",
            "--others",
            "--exclude-standard",
            "--",
            "modules",
            "pkgs/by-name",
        ],
        text=True,
    ).splitlines()
    for path in untracked:
        if path.endswith(".nix"):
            add_error(
                "untracked-nix",
                path,
                "未 git add，import-tree / pkgs-by-name 会静默忽略；请先 git add",
            )

    # 检查 pkgs/by-name/* 的包结构、hash 和图标规则，并与 scripts/up-pkgs.sh 的包表核对。
    up_table = load_up_pkgs_table()
    by_name_dir = REPO / "pkgs" / "by-name"
    actual_pkgs: set[str] = set()

    for pkg_dir in sorted(by_name_dir.iterdir()):
        if not pkg_dir.is_dir():
            continue
        name = pkg_dir.name
        actual_pkgs.add(name)
        pfile = pkg_dir / "package.nix"
        rel = str(pfile.relative_to(REPO))
        if not pfile.exists():
            add_error("pkg-layout", str(pkg_dir.relative_to(REPO)), "缺少 package.nix")
            continue

        if name not in up_table and name not in MANUAL_PKGS:
            add_error(
                "up-pkgs-sync",
                rel,
                f"包 `{name}` 不在 scripts/up-pkgs.sh 包表且未列入 MANUAL_PKGS",
            )

        code_lines = strip_nix_comments(
            pfile.read_text(encoding="utf-8", errors="replace")
        )
        for lineno, line in code_lines:
            if re.search(r'\bhash\s*=\s*""\s*;', line):
                add_error(
                    "empty-hash", f"{rel}:{lineno}", '空 hash = ""，请补全 SRI hash'
                )

        has_1024 = any("hicolor/1024x1024/apps" in line for _, line in code_lines)
        has_512_2x = any("hicolor/512x512@2/apps" in line for _, line in code_lines)
        if has_1024 and not has_512_2x:
            add_error(
                "hicolor-1024",
                rel,
                "仅安装 hicolor/1024x1024/apps（hicolor index.theme 未声明该档），应安装 512x512@2/apps 与 512x512/apps",
            )

    for stale in sorted(up_table - actual_pkgs):
        add_error(
            "up-pkgs-stale",
            "scripts/up-pkgs.sh",
            f"包表包含已不存在的包 `{stale}`，请从 pkg_table 移除",
        )

    # 扫描 modules 和 pkgs 中的禁止选项与高危配置。
    for root_name in ("modules", "pkgs"):
        root = REPO / root_name
        if not root.exists():
            continue
        for nix_file in sorted(root.rglob("*.nix")):
            rel = str(nix_file.relative_to(REPO))
            for lineno, line in strip_nix_comments(
                nix_file.read_text(encoding="utf-8", errors="replace")
            ):
                if re.search(r"\b(GDK_SCALE|GDK_DPI_SCALE)\b", line):
                    add_error(
                        "gdk-scale",
                        f"{rel}:{lineno}",
                        "禁止在包/模块中硬设 GDK_SCALE/GDK_DPI_SCALE（交给 compositor 缩放）",
                    )
                if "xdg.mimeApps.defaultApplicationPackages" in line:
                    add_error(
                        "hm-clobber",
                        f"{rel}:{lineno}",
                        "xdg.mimeApps.defaultApplicationPackages 会接管 ~/.config/mimeapps.list 并导致 HM 激活 clobber",
                    )

    for item in warnings:
        print(item, file=sys.stderr)
    for item in errors:
        print(item, file=sys.stderr)

    if errors:
        print(
            f"repo-guard 失败: {len(errors)} 错误, {len(warnings)} 警告",
            file=sys.stderr,
        )
        return 1

    print(f"repo-guard ok ({len(actual_pkgs)} 本地包, {len(warnings)} 警告)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
