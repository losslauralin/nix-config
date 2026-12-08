---
title: AppImage Upstreams
impact: MEDIUM
impactDescription: Wraps an AppImage without FUSE, and says when to extract instead
tags: appimage, appimageTools, wrapType2, gtk
---

# AppImage Upstreams

An AppImage is the second-best artifact to receive — better than an installer,
worse than a `.deb`, `.rpm`, or `.tar.gz`. It unpacks with plain tools and
carries its own libraries, so `appimageTools.wrapType2` is a complete package
in about ten lines:

```nix
{
  lib,
  appimageTools,
  fetchurl,
}:
appimageTools.wrapType2 {
  pname = "appname";
  version = "1.2.3";
  src = fetchurl {
    url = "https://example.com/appname-${version}-x86_64.AppImage";
    hash = "sha256-...";
  };
  meta = {
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    # ...
  };
}
```

`wrapType2` extracts the AppImage **at build time** and wraps the result. FUSE
is not needed at runtime, and `appimage-run` is not part of the answer — that
tool runs an AppImage as-is on a live system, which is a way to try one, not a
way to package one.

## Extract instead when

- The wrapper needs to control the environment (extra `wrapProgram` flags, a
  GTK/webview schema fix, a different `Exec`).
- The AppImage is Electron and its `chrome-sandbox` needs a setuid-free
  arrangement.
- You need to see what is inside before declaring dependencies:
  `appimageTools.extractType2 { name = "appname"; src = ...; }`, or
  `--appimage-extract` on a copy.

Extracted, the app's own `.so` files stay beside it; the system libraries it
expects still have to be declared, and `autoPatchelfHook` still applies.

## The trap for GTK and WebKitGTK apps

An AppImage bundles what its author bundled. A Tauri/WebKitGTK or GTK app
still expects the **host** to supply `libwebkit2gtk-4.1.so.0` and GTK at a
path it can find; the AppImage does not conjure them, and neither does
`appimage-run`. Those apps need the same `autoPatchelfHook` treatment as a
bare binary — and then the GSettings schema fix, which is
`gtk-webview-nixos-fix`'s subject, not this file's.

## Prefer an unpackable artifact over an AppImage

Repo precedent, `pkgs/by-name/piliplus/package.nix`: upstream's `.deb` was
chosen over its AppImage because `.deb` unpacks with `ar` + `tar` and yields
binaries that link system libraries normally, so `autoPatchelfHook` can
rewrite the interpreter and rpath. When upstream offers both, take the
`.deb`/`.rpm`/`.tar.gz`; take the AppImage when it is the only thing on offer.
