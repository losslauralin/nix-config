#!/usr/bin/env python3
"""Fast static repository guard (milliseconds, zero Nix evaluation).

Checks mechanically enforceable invariants:
  1. Untracked .nix / source.json files under modules/ or pkgs/by-name/ (via jj)
  2. pkgs/by-name/*/source.json schema & no inline GitHub Release URLs without source.json
  3. Empty hash = "" in package.nix or source.json
  4. hicolor/1024x1024/apps without 512x512@2/apps
  5. Packaging style & safety in pkgs/: no `rec {`, no `with pkgs;`, no absolute local src,
     no `appimage-run`, binaryNativeCode provenance on binary repacks, `test -d` assertion
     for gsettings-schemas, no hardcoded GDK_BACKEND, no host GPU/WebKit workarounds,
     no `--set` for XDG_DATA_DIRS / GIO_EXTRA_MODULES
  6. Module invariants in modules/: no derivation builders outside modules/flake-parts/,
     no `inputs` parameter in Den class modules (.nixos/.homeManager/.user),
     no host disk/mount paths outside modules/hosts/ & modules/flake-parts/
  7. Global forbidden options/env vars: GDK_SCALE, GDK_DPI_SCALE,
     xdg.mimeApps.defaultApplicationPackages, accept-flake-config = true,
     hardcoded /nix/store/<hash>- paths
  8. flake.nix retains its DO-NOT-EDIT generated header
  9. flake.lock has no duplicate GitHub owner/repo among root inputs
 10. Markdown docs/skills contain no broken repo-relative backtick path pointers
 11. Optional --commit-msg <file> validation (Conventional Commit shape, no literal \\n or $')

Usage:
  scripts/repo-guard.py [--strict] [--skip-vcs] [--commit-msg <file>]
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
PKG_REC_RE = re.compile(
    r"\b(?:mkDerivation|buildGoModule|buildRustPackage|buildNpmPackage)\s+rec\b"
)
WITH_PKGS_RE = re.compile(r"\bwith\s+pkgs\s*;")
ABS_SRC_RE = re.compile(r"\bsrc\s*=\s*/(?:home|Users|tmp|var|opt)/")
APPIMAGE_RUN_RE = re.compile(r"\bappimage-run\b")
GDK_BACKEND_RE = re.compile(r"\bGDK_BACKEND\b")
BINARY_TOOL_RE = re.compile(r"\b(?:autoPatchelfHook|autoPatchelf|appimageTools)\b")
DERIVATION_BUILDER_RE = re.compile(
    r"\b(?:stdenv\.mkDerivation|stdenvNoCC\.mkDerivation|buildGoModule|buildRustPackage|buildNpmPackage|appimageTools\.(?:wrapType2|extractType2))\b"
)
CLASS_MODULE_SIG_RE = re.compile(
    r"\.(nixos|homeManager|user)\s*=\s*\{([^}]*)\}\s*:", re.DOTALL
)
DOC_PATH_RE = re.compile(
    r"`((?:modules|pkgs|scripts|docs|\.agents/skills)/[A-Za-z0-9_./-]+)`"
)
DOC_GIT_CMD_RE = re.compile(
    r"(?<![A-Za-z0-9_-])git\s+(?:add|commit|push|pull|fetch|clone|checkout|switch|reset|stash|rebase|merge|branch|worktree|log|status|diff|ls-files|rev-parse)\b"
)
COMMIT_SUBJECT_RE = re.compile(
    r"^(feat|fix|chore|docs|refactor|test|ci|build|perf|style|revert)(\([a-z0-9_./-]+\))?: .+"
)

ErrorFn = Callable[[str, str, str], None]


def strip_nix_comments(text: str) -> list[tuple[int, str]]:
    return [
        (lineno, line)
        for lineno, line in enumerate(text.splitlines(), 1)
        if not line.lstrip().startswith("#")
    ]


def validate_source_json(sfile: Path, rel: str, add_error: ErrorFn) -> None:
    try:
        data = json.loads(sfile.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        add_error("source-json", rel, f"invalid JSON: {exc}")
        return

    if not isinstance(data, dict):
        add_error("source-json", rel, "top-level value must be a JSON object")
        return

    for key in REQUIRED_SOURCE_KEYS:
        val = data.get(key)
        if not isinstance(val, str) or not val:
            if key == "hash" and val == "":
                add_error("empty-hash", rel, 'empty hash = ""; provide an SRI hash')
            else:
                add_error("source-json", rel, f"missing or empty string field `{key}`")

    hash_val = data.get("hash")
    if isinstance(hash_val, str) and hash_val and not hash_val.startswith("sha256-"):
        add_error("source-json", rel, "hash must use sha256- SRI format")

    asset_regex = data.get("assetRegex")
    if isinstance(asset_regex, str) and asset_regex:
        try:
            re.compile(asset_regex)
        except re.error as exc:
            add_error("source-json", rel, f"invalid assetRegex: {exc}")

    auto_update = data.get("autoUpdate", True)
    if not isinstance(auto_update, bool):
        add_error("source-json", rel, "autoUpdate must be a boolean")
    elif auto_update:
        channel = data.get("channel", "stable")
        if channel not in ALLOWED_CHANNELS:
            add_error(
                "source-json",
                rel,
                f"invalid channel `{channel}`; expected stable or any",
            )
    else:
        reason = data.get("reason")
        if not isinstance(reason, str) or not reason.strip():
            add_error(
                "source-json",
                rel,
                "autoUpdate = false requires a non-empty reason",
            )


def check_commit_msg(msg_path: Path, add_error: ErrorFn) -> None:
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


def check_flake_files(repo: Path, add_error: ErrorFn) -> None:
    flake_nix = repo / "flake.nix"
    if flake_nix.exists():
        head = flake_nix.read_text(encoding="utf-8", errors="replace").splitlines()[:3]
        if not any("DO-NOT-EDIT" in line for line in head):
            add_error(
                "flake-nix-header",
                "flake.nix",
                "missing DO-NOT-EDIT header; regenerate via `just write-flake`",
            )

    lock_file = repo / "flake.lock"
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
                repo_name = locked.get("repo", "")
                if owner and repo_name:
                    gh_repos[f"{owner}/{repo_name}"] += 1
        for slug, count in sorted(gh_repos.items()):
            if count > 1:
                add_error(
                    "flake-lock-dup-root",
                    "flake.lock",
                    f"duplicate GitHub root input {slug} ({count} nodes); consolidate via follows",
                )


def check_doc_paths(repo: Path, add_error: ErrorFn) -> None:
    doc_candidates: list[Path] = []
    for name in ("AGENTS.md", "README.md", "CONTEXT.md"):
        p = repo / name
        if p.exists():
            doc_candidates.append(p)
    for sub in ("docs", ".agents/skills"):
        root = repo / sub
        if root.exists():
            doc_candidates.extend(sorted(root.rglob("*.md")))

    for doc in doc_candidates:
        rel = str(doc.relative_to(repo))
        in_fence = False
        for lineno, line in enumerate(
            doc.read_text(encoding="utf-8", errors="replace").splitlines(), 1
        ):
            sanitized = re.sub(r"\bjj\s+(?:--[a-z-]+\s+)*git\b", "JJ_GIT", line)
            sanitized = sanitized.replace("git+file://", "GIT_URI")
            if DOC_GIT_CMD_RE.search(sanitized):
                add_error(
                    "no-git-doc",
                    f"{rel}:{lineno}",
                    "repo docs must use jj commands, not standalone git CLI commands",
                )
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
                if not (repo / target).exists():
                    add_error(
                        "broken-doc-path",
                        f"{rel}:{lineno}",
                        f"referenced path `{target}` does not exist",
                    )


def check_untracked_jj(repo: Path, add_error: ErrorFn) -> None:
    """Detect .nix and source.json files not yet snapshotted by jj."""
    tracked = set(
        subprocess.check_output(
            [
                "jj",
                "--no-pager",
                "--repository",
                str(repo),
                "file",
                "list",
                "--ignore-working-copy",
                "--",
                "modules",
                "pkgs/by-name",
            ],
            text=True,
        ).splitlines()
    )

    disk_paths: list[str] = []
    modules_dir = repo / "modules"
    if modules_dir.exists():
        for p in sorted(modules_dir.rglob("*.nix")):
            if p.is_file():
                disk_paths.append(str(p.relative_to(repo)))

    by_name_dir = repo / "pkgs" / "by-name"
    if by_name_dir.exists():
        for p in sorted(by_name_dir.rglob("*")):
            if p.is_file() and (p.suffix == ".nix" or p.name == "source.json"):
                disk_paths.append(str(p.relative_to(repo)))

    for path in disk_paths:
        if path not in tracked:
            add_error(
                "untracked-nix",
                path,
                "untracked by jj; run `jj --no-pager st` to snapshot the working copy so import-tree / pkgs-by-name / flake eval sees it",
            )


def check_by_name_packages(repo: Path, add_error: ErrorFn) -> set[str]:
    by_name_dir = repo / "pkgs" / "by-name"
    actual_pkgs: set[str] = set()
    if not by_name_dir.exists():
        return actual_pkgs

    for pkg_dir in sorted(by_name_dir.iterdir()):
        if not pkg_dir.is_dir():
            continue
        name = pkg_dir.name
        actual_pkgs.add(name)
        pfile = pkg_dir / "package.nix"
        sfile = pkg_dir / "source.json"
        rel = str(pfile.relative_to(repo))
        if not pfile.exists():
            add_error(
                "pkg-layout", str(pkg_dir.relative_to(repo)), "missing package.nix"
            )
            continue

        has_source_json = sfile.exists()
        if has_source_json:
            validate_source_json(sfile, str(sfile.relative_to(repo)), add_error)

        code_lines = strip_nix_comments(
            pfile.read_text(encoding="utf-8", errors="replace")
        )
        code_body = "\n".join(line for _, line in code_lines)

        for lineno, line in code_lines:
            if re.search(r'\bhash\s*=\s*""\s*;', line):
                add_error(
                    "empty-hash",
                    f"{rel}:{lineno}",
                    'empty hash = ""; provide an SRI hash',
                )
            if not has_source_json and INLINE_GH_RELEASE_RE.search(line):
                add_error(
                    "inline-gh-release",
                    f"{rel}:{lineno}",
                    "GitHub Release artifacts must use sibling source.json + pkgs/lib/fetchGitHubRelease.nix instead of inline URLs",
                )
            if PKG_REC_RE.search(line):
                add_error(
                    "pkg-no-rec",
                    f"{rel}:{lineno}",
                    "use `finalAttrs:` instead of `rec {` in pkgs/by-name derivations",
                )
            if WITH_PKGS_RE.search(line):
                add_error(
                    "pkg-no-with-pkgs",
                    f"{rel}:{lineno}",
                    "pass dependencies as callPackage function arguments instead of `with pkgs;`",
                )

        has_1024 = any("hicolor/1024x1024/apps" in line for _, line in code_lines)
        has_512_2x = any("hicolor/512x512@2/apps" in line for _, line in code_lines)
        if has_1024 and not has_512_2x:
            add_error(
                "hicolor-1024",
                rel,
                "hicolor index.theme omits 1024x1024/apps; install to 512x512@2/apps and 512x512/apps",
            )

        if BINARY_TOOL_RE.search(code_body) and "binaryNativeCode" not in code_body:
            add_error(
                "pkg-binary-provenance",
                rel,
                "binary repack must declare `meta.sourceProvenance = [lib.sourceTypes.binaryNativeCode]`",
            )

    return actual_pkgs


def check_nix_trees(repo: Path, add_error: ErrorFn) -> None:
    for root_name in ("modules", "pkgs"):
        root = repo / root_name
        if not root.exists():
            continue
        for nix_file in sorted(root.rglob("*.nix")):
            rel = str(nix_file.relative_to(repo))
            is_host_or_fp = rel.startswith(("modules/hosts/", "modules/flake-parts/"))
            is_flake_parts = rel.startswith("modules/flake-parts/")
            raw_text = nix_file.read_text(encoding="utf-8", errors="replace")
            code_lines = strip_nix_comments(raw_text)
            code_body = "\n".join(line for _, line in code_lines)

            for lineno, line in code_lines:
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
                if (
                    root_name == "modules"
                    and not is_flake_parts
                    and DERIVATION_BUILDER_RE.search(line)
                ):
                    add_error(
                        "derivation-in-modules",
                        f"{rel}:{lineno}",
                        "derivation builders belong under pkgs/by-name/, not Den aspects in modules/",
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
                    if GDK_BACKEND_RE.search(line):
                        add_error(
                            "gdk-backend-in-pkg",
                            f"{rel}:{lineno}",
                            "do not hardcode GDK_BACKEND in pkgs/; let the session select Wayland",
                        )
                    if ABS_SRC_RE.search(line):
                        add_error(
                            "pkg-abs-src",
                            f"{rel}:{lineno}",
                            "absolute local src path breaks reproducibility",
                        )
                    if APPIMAGE_RUN_RE.search(line):
                        add_error(
                            "pkg-no-appimage-run",
                            f"{rel}:{lineno}",
                            "use appimageTools.wrapType2 or extract at build time instead of appimage-run",
                        )

            if (
                root_name == "pkgs"
                and "gsettings-schemas" in code_body
                and ("test -d" not in code_body or "glib-2.0/schemas" not in code_body)
            ):
                add_error(
                    "pkg-schema-assert",
                    rel,
                    "packages wrapping gsettings-schemas must assert `test -d .../glib-2.0/schemas` in postFixup",
                )

            if root_name == "modules":
                for match in CLASS_MODULE_SIG_RE.finditer(code_body):
                    if re.search(r"\binputs\b", match.group(2)):
                        add_error(
                            "class-module-inputs",
                            rel,
                            f"Den `.{match.group(1)}` class module cannot request `inputs`; capture `inputs` in the outer flake-parts module",
                        )


def run_guard(
    repo: Path,
    *,
    strict: bool = False,
    skip_vcs: bool = False,
) -> tuple[list[str], list[str], int]:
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

    if not skip_vcs:
        check_untracked_jj(repo, add_error)

    actual_pkgs = check_by_name_packages(repo, add_error)
    check_nix_trees(repo, add_error)
    check_flake_files(repo, add_error)
    check_doc_paths(repo, add_error)
    return errors, warnings, len(actual_pkgs)


def main() -> int:
    args = sys.argv[1:]
    strict = "--strict" in args
    skip_vcs = "--skip-vcs" in args
    commit_msg_file: Path | None = None
    if "--commit-msg" in args:
        idx = args.index("--commit-msg")
        if idx + 1 >= len(args):
            print("error: --commit-msg requires a file path", file=sys.stderr)
            return 2
        commit_msg_file = Path(args[idx + 1])

    if commit_msg_file is not None:
        errors: list[str] = []
        check_commit_msg(
            commit_msg_file,
            lambda rule, loc, msg: errors.append(f"[ERROR] ({rule}) {loc}: {msg}"),
        )
        for item in errors:
            print(item, file=sys.stderr)
        return 1 if errors else 0

    errors, warnings, pkg_count = run_guard(REPO, strict=strict, skip_vcs=skip_vcs)

    for item in warnings:
        print(item, file=sys.stderr)
    for item in errors:
        print(item, file=sys.stderr)

    if errors:
        print(
            f"repo-guard failed: {len(errors)} error(s), {len(warnings)} warning(s)",
            file=sys.stderr,
        )
        return 1

    print(f"repo-guard ok ({pkg_count} local pkgs, {len(warnings)} warnings)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
