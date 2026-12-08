#!/usr/bin/env python3
"""Fast static repository guard (milliseconds, zero Nix evaluation).

Checks mechanically enforceable invariants:
  1. Untracked .nix / source.json files under modules/ or pkgs/by-name/
  2. pkgs/by-name/*/source.json schema & no inline GitHub Release URLs without source.json
  3. Empty hash = "" in package.nix or source.json
  4. hicolor/1024x1024/apps without 512x512@2/apps
  5. Forbidden options/env vars: GDK_SCALE, GDK_DPI_SCALE, xdg.mimeApps.defaultApplicationPackages,
     accept-flake-config = true, hardcoded /nix/store/ paths
  6. Host-only facts (/dev/disk/, /dev/nvme, /mnt/) outside modules/hosts/ & modules/flake-parts/
  7. Host-only GPU/WebKit workarounds inside pkgs/
  8. wrapProgram using --set XDG_DATA_DIRS or --set GIO_EXTRA_MODULES instead of --prefix/--suffix
  9. flake.nix retains its DO-NOT-EDIT generated header
 10. flake.lock has no duplicate GitHub owner/repo among root inputs
 11. Markdown docs/skills contain no broken repo-relative backtick path pointers
 12. Optional --commit-msg <file> validation (Conventional Commit shape, no literal \\n or $')

Usage:
  scripts/repo-guard.py [--strict] [--commit-msg <file>]
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections import Counter
from collections.abc import Callable
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
REQUIRED_SOURCE_KEYS = ("repo", "assetRegex", "version", "tag", "asset", "hash")
ALLOWED_CHANNELS = {"stable", "any"}
INLINE_GH_RELEASE_RE = re.compile(
    r"https?://github\.com/[^/]+/[^/]+/releases/download/"
)
HOST_FACT_RE = re.compile(r"(/dev/disk/by-(?:uuid|id)/|/dev/nvme|/mnt/[A-Za-z0-9_.-]+)")
HARDCODED_STORE_RE = re.compile(r"/nix/store/[a-z0-9]{32}-")
DRIVER_MITIGATION_RE = re.compile(
    r"\b(__NV_DISABLE_EXPLICIT_SYNC|WEBKIT_DISABLE_DMABUF_RENDERER|WEBKIT_SKIA_ENABLE_CPU_RENDERING)\b"
)
WRAP_SET_ENV_RE = re.compile(r"--set\s+(XDG_DATA_DIRS|GIO_EXTRA_MODULES)\b")
ACCEPT_FLAKE_CFG_RE = re.compile(r"\baccept-flake-config\s*=\s*true\b")
DOC_PATH_RE = re.compile(
    r"`((?:modules|pkgs|scripts|docs|\.agents/skills)/[A-Za-z0-9_./-]+)`"
)
COMMIT_SUBJECT_RE = re.compile(
    r"^(feat|fix|chore|docs|refactor|test|ci|build|perf|style|revert)(\([a-z0-9_./-]+\))?: .+"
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


def check_commit_msg(
    msg_path: Path, add_error: Callable[[str, str, str], None]
) -> None:
    try:
        raw = msg_path.read_text(encoding="utf-8")
    except OSError as exc:
        add_error("commit-msg", str(msg_path), f"cannot read commit message: {exc}")
        return
    lines = [ln for ln in raw.splitlines() if not ln.startswith("#")]
    if not lines or not lines[0].strip():
        add_error("commit-msg", str(msg_path), "empty commit subject")
        return
    subject = lines[0]
    if "\\n" in subject or "$'" in subject:
        add_error(
            "commit-msg",
            str(msg_path),
            "literal \\n or $' in subject; pass multiline message via stdin heredoc",
        )
    if not COMMIT_SUBJECT_RE.match(subject):
        add_error(
            "commit-msg",
            str(msg_path),
            f"subject must match 'type(scope): summary', got: {subject!r}",
        )


def check_flake_files(add_error: Callable[[str, str, str], None]) -> None:
    flake_nix = REPO / "flake.nix"
    if flake_nix.exists():
        head = flake_nix.read_text(encoding="utf-8", errors="replace").splitlines()[:3]
        if not any("DO-NOT-EDIT" in line for line in head):
            add_error(
                "flake-nix-header",
                "flake.nix",
                "missing DO-NOT-EDIT header; regenerate via `just write-flake`",
            )

    lock_file = REPO / "flake.lock"
    if lock_file.exists():
        try:
            lock = json.loads(lock_file.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            add_error("flake-lock", "flake.lock", f"invalid JSON: {exc}")
            return
        nodes = lock.get("nodes", {})
        root_inputs = nodes.get("root", {}).get("inputs", {})
        gh_repos: Counter[str] = Counter()
        for val in root_inputs.values():
            if not isinstance(val, str):
                continue
            locked = nodes.get(val, {}).get("locked", {})
            if locked.get("type") == "github":
                owner = locked.get("owner", "")
                repo = locked.get("repo", "")
                if owner and repo:
                    gh_repos[f"{owner}/{repo}"] += 1
        for slug, count in sorted(gh_repos.items()):
            if count > 1:
                add_error(
                    "flake-lock-dup-root",
                    "flake.lock",
                    f"duplicate GitHub root input {slug} ({count} nodes); consolidate via follows",
                )


def check_doc_paths(add_error: Callable[[str, str, str], None]) -> None:
    doc_candidates: list[Path] = []
    for name in ("AGENTS.md", "CONTEXT.md"):
        p = REPO / name
        if p.exists():
            doc_candidates.append(p)
    for sub in ("docs", ".agents/skills"):
        root = REPO / sub
        if root.exists():
            doc_candidates.extend(sorted(root.rglob("*.md")))

    for doc in doc_candidates:
        rel = str(doc.relative_to(REPO))
        in_fence = False
        for lineno, line in enumerate(
            doc.read_text(encoding="utf-8", errors="replace").splitlines(), 1
        ):
            if line.lstrip().startswith("```"):
                in_fence = not in_fence
                continue
            if in_fence:
                continue
            for match in DOC_PATH_RE.finditer(line):
                target = match.group(1).rstrip("/")
                if any(tok in target for tok in ("<", ">", "*", "...")):
                    continue
                if target.startswith("pkgs/by-name/qq/"):
                    continue
                if not (REPO / target).exists():
                    add_error(
                        "broken-doc-path",
                        f"{rel}:{lineno}",
                        f"referenced path `{target}` does not exist",
                    )


def main() -> int:
    args = sys.argv[1:]
    strict = "--strict" in args
    commit_msg_file: Path | None = None
    if "--commit-msg" in args:
        idx = args.index("--commit-msg")
        if idx + 1 >= len(args):
            print("error: --commit-msg requires a file path", file=sys.stderr)
            return 2
        commit_msg_file = Path(args[idx + 1])

    errors: list[str] = []
    warnings: list[str] = []

    def add_error(rule: str, loc: str, msg: str) -> None:
        errors.append(f"[ERROR] ({rule}) {loc}: {msg}")

    def add_warn(rule: str, loc: str, msg: str) -> None:
        if strict:
            add_error(rule, loc, msg)
        else:
            warnings.append(f"[WARN ] ({rule}) {loc}: {msg}")

    _ = add_warn

    if commit_msg_file is not None:
        check_commit_msg(commit_msg_file, add_error)
        for item in errors:
            print(item, file=sys.stderr)
        return 1 if errors else 0

    # Check untracked .nix and source.json files under modules/ and pkgs/by-name/.
    # `git ls-files` is the right query even in this jj repo: every `jj` command snapshots the
    # working copy and exports it to `.git`, and that exported view is exactly what import-tree
    # and pkgs-by-name-for-flake-parts read. A file jj has not exported yet shows up here as
    # untracked, which is the failure this rule is meant to catch.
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
                "untracked by VCS; run `jj st` to snapshot the working copy (a `git add` is a no-op here, jj owns the index) so import-tree / pkgs-by-name / flake eval sees it",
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

    # Scan modules and pkgs for forbidden options, env vars, and boundary leaks.
    for root_name in ("modules", "pkgs"):
        root = REPO / root_name
        if not root.exists():
            continue
        for nix_file in sorted(root.rglob("*.nix")):
            rel = str(nix_file.relative_to(REPO))
            is_host_or_fp = rel.startswith(("modules/hosts/", "modules/flake-parts/"))
            for lineno, line in strip_nix_comments(
                nix_file.read_text(encoding="utf-8", errors="replace")
            ):
                if re.search(r"\b(GDK_SCALE|GDK_DPI_SCALE)\b", line):
                    add_error(
                        "gdk-scale",
                        f"{rel}:{lineno}",
                        "do not hardcode GDK_SCALE/GDK_DPI_SCALE; let the compositor scale",
                    )
                if "xdg.mimeApps.defaultApplicationPackages" in line:
                    add_error(
                        "hm-clobber",
                        f"{rel}:{lineno}",
                        "xdg.mimeApps.defaultApplicationPackages clobbers ~/.config/mimeapps.list on HM activation",
                    )
                if HARDCODED_STORE_RE.search(line):
                    add_error(
                        "hardcoded-nix-store",
                        f"{rel}:{lineno}",
                        "hardcoded /nix/store/<hash> path dies on nix store gc",
                    )
                if ACCEPT_FLAKE_CFG_RE.search(line):
                    add_error(
                        "accept-flake-config",
                        f"{rel}:{lineno}",
                        "accept-flake-config = true globally trusts arbitrary flake nixConfig",
                    )
                if (
                    root_name == "modules"
                    and not is_host_or_fp
                    and HOST_FACT_RE.search(line)
                ):
                    add_error(
                        "host-fact-in-capability",
                        f"{rel}:{lineno}",
                        "machine disk/mount path belongs in modules/hosts/<host>/, not a capability aspect",
                    )
                if root_name == "pkgs":
                    if DRIVER_MITIGATION_RE.search(line):
                        add_error(
                            "driver-mitigation-in-pkg",
                            f"{rel}:{lineno}",
                            "host-specific GPU/WebKit workaround belongs in modules/hosts/<host>/, not pkgs/",
                        )
                    if WRAP_SET_ENV_RE.search(line):
                        add_error(
                            "wrap-set-env",
                            f"{rel}:{lineno}",
                            "use --prefix XDG_DATA_DIRS or --suffix GIO_EXTRA_MODULES instead of --set",
                        )

    check_flake_files(add_error)
    check_doc_paths(add_error)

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
