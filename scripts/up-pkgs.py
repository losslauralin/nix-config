#!/usr/bin/env python3
"""自动扫描 pkgs/by-name/*/source.json，把本地包更新到上游最新 GitHub release。

本脚本只查询 GitHub release 元数据，不下载 release asset。GitHub API 在每个
asset 的 digest 字段提供 `sha256:<hex>`，与 fetchurl 所需 SRI hash 字节相同，
仅编码不同。

用法:
  up-pkgs.py [--dry-run] [--names] [--manual-info] [<包名>...]
    --names        按行打印所有启用自动更新的本地包名，供 justfile 读取。
    --manual-info  打印所有未启用自动更新的本地包及原因，供提示使用。
    --dry-run      只输出计划变更，不写入文件。设置 DRY_RUN=1 效果相同。

单个包失败不会中断后续更新；若存在任何失败，脚本末尾返回退出码 1。
"""

from __future__ import annotations

import base64
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

REPO = Path(__file__).resolve().parent.parent
BY_NAME_DIR = REPO / "pkgs" / "by-name"
VALID_CHANNELS = {"stable", "any"}
AutoPackages = dict[str, tuple[Path, dict[str, Any]]]


def load_packages() -> tuple[AutoPackages, dict[str, str], dict[str, str]]:
    """扫描 pkgs/by-name/*，返回 (自动更新包, 非自动更新包及说明, 解析失败的包)。"""
    auto_pkgs: AutoPackages = {}
    manual_pkgs: dict[str, str] = {}
    bad_sources: dict[str, str] = {}

    if not BY_NAME_DIR.is_dir():
        return auto_pkgs, manual_pkgs, bad_sources

    for pkg_dir in sorted(BY_NAME_DIR.iterdir()):
        if not pkg_dir.is_dir():
            continue
        name = pkg_dir.name
        source_path = pkg_dir / "source.json"
        pkg_path = pkg_dir / "package.nix"

        if source_path.is_file():
            try:
                data = json.loads(source_path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as exc:
                bad_sources[name] = f"读取 {source_path.relative_to(REPO)} 失败: {exc}"
                continue
            if not isinstance(data, dict):
                bad_sources[name] = (
                    f"{source_path.relative_to(REPO)} 顶层必须是 JSON 对象"
                )
                continue
            if data.get("autoUpdate", True):
                auto_pkgs[name] = (source_path, data)
            else:
                reason = str(data.get("reason") or "").strip()
                manual_pkgs[name] = reason or "source.json 显式关闭了自动更新"
        elif pkg_path.is_file():
            manual_pkgs[name] = (
                f"没有 source.json（非 GitHub Release 自动更新包），请查看 pkgs/by-name/{name}/package.nix"
            )

    return auto_pkgs, manual_pkgs, bad_sources


def sri_from_hex(hex_digest: str) -> str | None:
    """将 64 位十六进制 sha256 摘要转换为 Nix SRI 字符串。"""
    if not re.fullmatch(r"[0-9a-fA-F]{64}", hex_digest):
        return None
    raw = bytes.fromhex(hex_digest)
    return f"sha256-{base64.b64encode(raw).decode('ascii')}"


def parse_paginated_json(raw: str) -> list[dict[str, Any]]:
    """合并 `gh api --paginate` 连续输出的多页 JSON 数组。"""
    decoder = json.JSONDecoder()
    releases: list[dict[str, Any]] = []
    idx = 0
    length = len(raw)
    while idx < length:
        while idx < length and raw[idx].isspace():
            idx += 1
        if idx >= length:
            break
        chunk, idx = decoder.raw_decode(raw, idx)
        if isinstance(chunk, list):
            for item in chunk:
                if (
                    isinstance(item, dict)
                    and not item.get("draft", False)
                    and item.get("published_at")
                ):
                    releases.append(item)
    return releases


def fetch_releases(repo: str, channel: str) -> list[dict[str, Any]]:
    """查询指定仓库的 GitHub release 元数据。"""
    if channel == "any":
        cmd = ["gh", "api", "--paginate", f"repos/{repo}/releases?per_page=100"]
    else:
        cmd = ["gh", "api", f"repos/{repo}/releases/latest"]

    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        err_text = (proc.stderr or proc.stdout).strip()
        first_line = (
            err_text.splitlines()[0] if err_text else f"退出码 {proc.returncode}"
        )
        raise RuntimeError(f"取 {repo} 的 release 元数据失败: {first_line}")

    if channel == "any":
        return parse_paginated_json(proc.stdout)

    latest = json.loads(proc.stdout)
    return [latest] if isinstance(latest, dict) else []


def extract_version(tag: str) -> str:
    """取 tag 中最后一个 `v` 后紧跟数字的片段作为版本号，匹配不到时保留原 tag。"""
    match = re.search(r"v([0-9].*)$", tag)
    return match.group(1) if match else tag


def write_json_atomic(path: Path, data: dict[str, Any]) -> None:
    """原子写回 source.json，保持原有文件权限与 2 空格缩进格式。"""
    mode = stat.S_IMODE(path.stat().st_mode)
    content = f"{json.dumps(data, indent=2, ensure_ascii=False)}\n"
    tmp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=path.parent,
            prefix=".source.",
            suffix=".tmp",
            delete=False,
        ) as tmp:
            tmp.write(content)
            tmp_path = Path(tmp.name)
        os.chmod(tmp_path, mode)
        os.replace(tmp_path, path)
    except Exception:
        if tmp_path is not None:
            tmp_path.unlink(missing_ok=True)
        raise


def update_one(
    name: str,
    auto_pkgs: dict[str, tuple[Path, dict[str, Any]]],
    manual_pkgs: dict[str, str],
    bad_sources: dict[str, str],
    dry_run: bool,
) -> tuple[str, str]:
    """处理单个包并返回 (状态, 详情)。"""
    if name in bad_sources:
        return "failed", bad_sources[name]
    if name in manual_pkgs:
        return "failed", manual_pkgs[name]
    if name not in auto_pkgs:
        near = [pkg for pkg in auto_pkgs if pkg.startswith(f"{name}-")]
        if near:
            return (
                "failed",
                f"不在 pkgs/by-name/*/source.json 自动更新包中; {name} 已经拆成: {' '.join(near)}",
            )
        return "failed", f"没有 pkgs/by-name/{name}/source.json"

    source_path, data = auto_pkgs[name]
    repo = data.get("repo")
    asset_regex = data.get("assetRegex")
    channel = data.get("channel", "stable")

    if not isinstance(repo, str) or not repo:
        return "failed", f"{source_path.relative_to(REPO)} 缺少有效的 repo"
    if not isinstance(asset_regex, str) or not asset_regex:
        return "failed", f"{source_path.relative_to(REPO)} 缺少有效的 assetRegex"
    if channel not in VALID_CHANNELS:
        return "failed", f"{source_path.relative_to(REPO)} 的 channel `{channel}` 无效"

    try:
        pattern = re.compile(asset_regex)
    except re.error as exc:
        return "failed", f"{source_path.relative_to(REPO)} 的 assetRegex 无效: {exc}"

    try:
        releases = fetch_releases(repo, channel)
    except (RuntimeError, json.JSONDecodeError) as exc:
        return "failed", str(exc)

    if channel == "any":
        candidates = [
            rel
            for rel in releases
            if any(
                pattern.search(asset.get("name", ""))
                for asset in rel.get("assets", [])
                if isinstance(asset, dict)
            )
        ]
        if not candidates:
            return (
                "failed",
                f"{repo} 扫了 {len(releases)} 个 release, 没有一个带 {asset_regex} 的 asset",
            )
        rel = max(candidates, key=lambda item: str(item.get("published_at", "")))
    else:
        if not releases:
            return "failed", f"{repo} 没有可用的 release (通道 {channel})"
        rel = releases[0]

    tag = str(rel.get("tag_name") or "")
    if not tag:
        return "failed", f"{repo} 没有可用的 release (通道 {channel})"

    version = extract_version(tag)
    assets = [asset for asset in rel.get("assets", []) if isinstance(asset, dict)]
    matched = [
        asset for asset in assets if pattern.search(str(asset.get("name") or ""))
    ]
    if len(matched) != 1:
        return (
            "failed",
            f"{repo} {tag} 里匹配 {asset_regex} 的 asset 有 {len(matched)} 个, 该是 1 个",
        )

    asset_obj = matched[0]
    asset_name = str(asset_obj.get("name") or "")
    digest = str(asset_obj.get("digest") or "")
    if not digest.startswith("sha256:"):
        return (
            "failed",
            f"{asset_name} 上游没给 sha256 digest, 那就只能下载重算, 本脚本不做",
        )

    sri = sri_from_hex(digest.removeprefix("sha256:"))
    if sri is None:
        return "failed", f"{asset_name} 的 digest 不是合法 sha256: {digest}"

    cur_ver = str(data.get("version") or "")
    cur_tag = str(data.get("tag") or "")
    cur_asset = str(data.get("asset") or "")
    cur_hash = str(data.get("hash") or "")

    if (cur_ver, cur_tag, cur_asset, cur_hash) == (version, tag, asset_name, sri):
        return "unchanged", version

    if dry_run:
        return "would", f"{cur_ver} -> {version} ({asset_name})"

    updated_data = dict(data)
    updated_data["version"] = version
    updated_data["tag"] = tag
    updated_data["asset"] = asset_name
    updated_data["hash"] = sri
    try:
        write_json_atomic(source_path, updated_data)
    except OSError as exc:
        return "failed", f"写入 {source_path.relative_to(REPO)} 失败: {exc}"

    return "updated", f"{cur_ver} -> {version} ({asset_name})"


def main(argv: list[str]) -> int:
    dry_run = os.environ.get("DRY_RUN") == "1"
    names_only = False
    manual_info = False
    want: list[str] = []

    for arg in argv:
        if arg == "--dry-run":
            dry_run = True
        elif arg == "--names":
            names_only = True
        elif arg == "--manual-info":
            manual_info = True
        elif arg.startswith("-"):
            print(f"不认识的选项: {arg}", file=sys.stderr)
            return 2
        else:
            want.append(arg)

    auto_pkgs, manual_pkgs, bad_sources = load_packages()

    if names_only:
        for name in auto_pkgs:
            print(name)
        return 0

    if manual_info:
        for name, reason in manual_pkgs.items():
            print(f"{name}: {reason}")
        for name, err in bad_sources.items():
            print(f"{name}: {err}")
        return 0

    if not want:
        print(
            "用法: up-pkgs.py [--dry-run] [--names] [--manual-info] <包名>...",
            file=sys.stderr,
        )
        return 2

    updated: list[str] = []
    unchanged: list[str] = []
    failed: list[str] = []

    for name in want:
        kind, detail = update_one(name, auto_pkgs, manual_pkgs, bad_sources, dry_run)
        if kind == "updated":
            updated.append(name)
            print(f"更新    {name:<18} {detail}")
        elif kind == "would":
            updated.append(name)
            print(f"将更新  {name:<18} {detail}")
        elif kind == "unchanged":
            unchanged.append(name)
        else:
            failed.append(name)
            print(f"失败    {name:<18} {detail}", file=sys.stderr)

    prefix = "dry-run: " if dry_run else ""
    print(
        f"{prefix}本地包: {len(updated)} 更新 / {len(unchanged)} 未变 / {len(failed)} 失败"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
