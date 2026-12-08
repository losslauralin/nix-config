#!/usr/bin/env python3
"""Unit tests for scripts/repo-guard.py mechanical invariants."""

from __future__ import annotations

import importlib.util
import json
import sys
import tempfile
import unittest
from pathlib import Path

GUARD_PATH = Path(__file__).resolve().parent / "repo-guard.py"
SPEC = importlib.util.spec_from_file_location("repo_guard", GUARD_PATH)
assert SPEC and SPEC.loader
repo_guard = importlib.util.module_from_spec(SPEC)
sys.modules["repo_guard"] = repo_guard
SPEC.loader.exec_module(repo_guard)


def write_text(root: Path, rel: str, content: str) -> Path:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return path


class RepoGuardTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)
        write_text(
            self.repo,
            "flake.nix",
            "# DO-NOT-EDIT. This file was auto-generated using github:vic/flake-file.\n{}\n",
        )
        write_text(
            self.repo,
            "flake.lock",
            json.dumps({"nodes": {"root": {"inputs": {}}}}),
        )

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def rules_triggered(self) -> set[str]:
        errors, _, _ = repo_guard.run_guard(self.repo, skip_vcs=True)
        out: set[str] = set()
        for err in errors:
            # Format: "[ERROR] (rule) loc: msg"
            rule = err.split("(", 1)[1].split(")", 1)[0]
            out.add(rule)
        return out

    def test_clean_repo_passes(self) -> None:
        write_text(
            self.repo,
            "pkgs/by-name/demo/source.json",
            json.dumps(
                {
                    "repo": "org/demo",
                    "assetRegex": "^demo\\.tar\\.gz$",
                    "version": "1.0.0",
                    "tag": "v1.0.0",
                    "asset": "demo.tar.gz",
                    "hash": "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
                }
            ),
        )
        write_text(
            self.repo,
            "pkgs/by-name/demo/package.nix",
            """{lib, stdenv, autoPatchelfHook}:
stdenv.mkDerivation (finalAttrs: {
  pname = "demo";
  version = "1.0.0";
  nativeBuildInputs = [autoPatchelfHook];
  meta.sourceProvenance = [lib.sourceTypes.binaryNativeCode];
})
""",
        )
        write_text(
            self.repo,
            "modules/cli/demo.nix",
            """{inputs, ...}: {
  lossilk.cli._.demo.homeManager = {pkgs, ...}: {
    home.packages = [pkgs.local.demo];
  };
}
""",
        )
        self.assertEqual(self.rules_triggered(), set())

    def test_pkg_no_rec_and_with_pkgs(self) -> None:
        write_text(
            self.repo,
            "pkgs/by-name/bad/package.nix",
            """{pkgs}:
pkgs.stdenv.mkDerivation rec {
  pname = "bad";
  buildInputs = with pkgs; [zlib];
}
""",
        )
        self.assertTrue({"pkg-no-rec", "pkg-no-with-pkgs"} <= self.rules_triggered())

    def test_pkg_binary_provenance(self) -> None:
        write_text(
            self.repo,
            "pkgs/by-name/binpkg/package.nix",
            """{stdenv, autoPatchelfHook}:
stdenv.mkDerivation {
  pname = "binpkg";
  nativeBuildInputs = [autoPatchelfHook];
}
""",
        )
        self.assertIn("pkg-binary-provenance", self.rules_triggered())

    def test_pkg_schema_assert_required(self) -> None:
        write_text(
            self.repo,
            "pkgs/by-name/gtkapp/package.nix",
            """{stdenv, gtk3}:
stdenv.mkDerivation {
  pname = "gtkapp";
  postFixup = ''
    wrapProgram $out/bin/gtkapp --prefix XDG_DATA_DIRS : ${gtk3}/share/gsettings-schemas/${gtk3.name}
  '';
}
""",
        )
        self.assertIn("pkg-schema-assert", self.rules_triggered())

    def test_pkg_gdk_backend_abs_src_appimage_run(self) -> None:
        write_text(
            self.repo,
            "pkgs/by-name/ugly/package.nix",
            """{stdenv}:
stdenv.mkDerivation {
  pname = "ugly";
  src = /home/loss/Downloads/ugly.tar.gz;
  postFixup = ''
    wrapProgram $out/bin/ugly --set GDK_BACKEND x11
    appimage-run ./foo.AppImage
  '';
}
""",
        )
        self.assertTrue(
            {"gdk-backend-in-pkg", "pkg-abs-src", "pkg-no-appimage-run"}
            <= self.rules_triggered()
        )

    def test_derivation_in_modules_and_class_module_inputs(self) -> None:
        write_text(
            self.repo,
            "modules/cli/bad.nix",
            """{
  lossilk.cli._.bad.homeManager = {pkgs, inputs, ...}: {
    home.packages = [(pkgs.stdenv.mkDerivation {pname = "x";})];
  };
}
""",
        )
        self.assertTrue(
            {"derivation-in-modules", "class-module-inputs"} <= self.rules_triggered()
        )

    def test_no_git_doc_rule(self) -> None:
        write_text(self.repo, "AGENTS.md", "Run `git add .` before eval.\n")
        self.assertIn("no-git-doc", self.rules_triggered())

        write_text(
            self.repo,
            "AGENTS.md",
            "Run `jj --no-pager st` and `jj git clone` (never run `git`).\n",
        )
        self.assertNotIn("no-git-doc", self.rules_triggered())

    def test_commit_msg_validation(self) -> None:
        bad = write_text(self.repo, "bad.msg", "updated stuff")
        errs: list[str] = []
        repo_guard.check_commit_msg(bad, lambda r, l, m: errs.append(r))
        self.assertEqual(errs, ["commit-msg"])

        good = write_text(self.repo, "good.msg", "feat(guard): enforce pkg rules\n")
        errs.clear()
        repo_guard.check_commit_msg(good, lambda r, l, m: errs.append(r))
        self.assertEqual(errs, [])


if __name__ == "__main__":
    unittest.main()
