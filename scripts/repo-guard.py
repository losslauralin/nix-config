#!/usr/bin/env python3
"""仓库快速静态守卫 (毫秒级、零 Nix 求值)。

检查纯文本/Git 层面即可判定的高危静默失效:
  1. modules/ 或 pkgs/by-name/ 下未 git add 的 .nix 与 source.json 文件
  2. pkgs/by-name/*/source.json 结构校验，以及禁止在无 source.json 时内联 GitHub release 下载链接
  3. pkgs/by-name/*/package.nix 或 source.json 残留空 hash = ""
  4. pkgs/by-name/*/package.nix 仅安装 hicolor/1024x1024/apps 缺 512x512@2/apps
  5. modules/ 与 pkgs/ 中禁止的 GDK_SCALE / GDK_DPI_SCALE 与 HM clobber 高危选项

用法:
  scripts/repo-guard.py [--strict]
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
REQUIRED_SOURCE_KEYS = ("repo", "assetRegex", "version", "tag", "asset", "hash")
ALLOWED_CHANNELS = {"stable", "any"}
INLINE_GH_RELEASE_RE = re.compile(
    r"https?://github\.com/[^/]+/[^/]+/releases/download/"
)


def strip_nix_comments(text: str) -> list[tuple[int, str]]:
    return [
        (lineno, line)
        for lineno, line in enumerate(text.splitlines(), 1)
        if not line.lstrip().startswith("#")
    ]


def validate_source_json(
    sfile: Path, rel: str, add_error: Callable[[str, str, str], None]
) -> None:
    try:
        data = json.loads(sfile.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        add_error("source-json", rel, f"非法 JSON: {exc}")
        return

    if not isinstance(data, dict):
        add_error("source-json", rel, "顶层必须是 JSON 对象")
        return

    for key in REQUIRED_SOURCE_KEYS:
        val = data.get(key)
        if not isinstance(val, str) or not val:
            if key == "hash" and val == "":
                add_error("empty-hash", rel, '空 hash = ""，请补全 SRI hash')
            else:
                add_error("source-json", rel, f"缺少或为空的字符串字段 `{key}`")

    hash_val = data.get("hash")
    if isinstance(hash_val, str) and hash_val and not hash_val.startswith("sha256-"):
        add_error("source-json", rel, "hash 必须使用 sha256- 开头的 SRI 格式")

    asset_regex = data.get("assetRegex")
    if isinstance(asset_regex, str) and asset_regex:
        try:
            re.compile(asset_regex)
        except re.error as exc:
            add_error("source-json", rel, f"assetRegex 正则无效: {exc}")

    auto_update = data.get("autoUpdate", True)
    if not isinstance(auto_update, bool):
        add_error("source-json", rel, "autoUpdate 必须为布尔值")
    elif auto_update:
        channel = data.get("channel", "stable")
        if channel not in ALLOWED_CHANNELS:
            add_error(
                "source-json", rel, f"channel `{channel}` 无效，只支持 stable 或 any"
            )
    else:
        reason = data.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            add_error("source-json", rel, "autoUpdate = false 时必须填写非空 reason")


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

    # 保持扩展分支兼容，避免 ruff 报未使用函数。
    _ = add_warn

    # 检查尚未 git add 的 .nix 与 source.json 文件。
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
        if path.endswith(".nix") or (
            path.startswith("pkgs/by-name/") and path.endswith("/source.json")
        ):
            add_error(
                "untracked-nix",
                path,
                "未 git add，import-tree / pkgs-by-name / flake 求值会静默忽略；请先 git add",
            )

    # 检查 pkgs/by-name/* 的包结构、source.json、hash 和图标规则。
    by_name_dir = REPO / "pkgs" / "by-name"
    actual_pkgs: set[str] = set()

    for pkg_dir in sorted(by_name_dir.iterdir()):
        if not pkg_dir.is_dir():
            continue
        name = pkg_dir.name
        actual_pkgs.add(name)
        pfile = pkg_dir / "package.nix"
        sfile = pkg_dir / "source.json"
        rel = str(pfile.relative_to(REPO))
        if not pfile.exists():
            add_error("pkg-layout", str(pkg_dir.relative_to(REPO)), "缺少 package.nix")
            continue

        has_source_json = sfile.exists()
        if has_source_json:
            validate_source_json(sfile, str(sfile.relative_to(REPO)), add_error)

        code_lines = strip_nix_comments(
            pfile.read_text(encoding="utf-8", errors="replace")
        )
        for lineno, line in code_lines:
            if re.search(r'\bhash\s*=\s*""\s*;', line):
                add_error(
                    "empty-hash", f"{rel}:{lineno}", '空 hash = ""，请补全 SRI hash'
                )
            if not has_source_json and INLINE_GH_RELEASE_RE.search(line):
                add_error(
                    "inline-gh-release",
                    f"{rel}:{lineno}",
                    "GitHub Release 产物请放入同目录 source.json 并调用 fetchGitHubRelease.nix，不要内联下载地址",
                )

        has_1024 = any("hicolor/1024x1024/apps" in line for _, line in code_lines)
        has_512_2x = any("hicolor/512x512@2/apps" in line for _, line in code_lines)
        if has_1024 and not has_512_2x:
            add_error(
                "hicolor-1024",
                rel,
                "仅安装 hicolor/1024x1024/apps（hicolor index.theme 未声明该档），应安装 512x512@2/apps 与 512x512/apps",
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
