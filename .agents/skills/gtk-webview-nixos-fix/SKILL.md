---
name: gtk-webview-nixos-fix
description: Fix GTK/WebKitGTK apps that launch fine on NixOS but do not work — a UI that renders too small with a clipped header and a mostly blank window, a process that aborts when a GTK dialog such as a file chooser opens, remote images and icons that never render, a window that opens white or freezes mid-paint, or a window and its content that disagree about scale. Use when packaging a Tauri/WebKitGTK/GTK app under pkgs/by-name, or when such an app looks broken while its backend is demonstrably healthy.
---

# GTK/WebView on NixOS

Purpose: recognise the environment gaps that make a GTK/WebKitGTK app look
broken on NixOS while the app itself is fine, and fix them in the package
wrapper rather than the app.

These failures share a shape. The app launches, its backend works, and the UI is
still unusable — so it reads as an upstream bug when it is a missing piece of
the runtime environment. NixOS puts *system profile* packages on the shared
search paths, and a store package is not one; the derivation is where the
missing piece goes.

**Match the failure before you add anything.** Each gap below names the symptom
that identifies it and the evidence that confirms it. A wrapper delta the app's
own failure did not ask for is a copy of someone else's fix: it pays load, it
hides the real cause, and for a schema directory it looks identical whether or
not it did anything.

Gap 1 and Gap 2 are environment gaps of that shape. Gap 3 is a wrong choice
made in the wrapper. Gap 4 is driver-side and stays out of the package.

## Gap 1: the app cannot read desktop settings

**Symptom.** Any of:

- The whole UI renders small — every dimension shrinks together, as if the
  design were zoomed out — the top of the window is clipped, and the rest is
  mostly blank. The same at any window size.
- The process aborts when a GTK dialog opens, with a fatal error in GLib's
  `g_error` family rather than a caught error. A file chooser is the usual
  trigger (「选择图片」/「Choose a picture…」/「Browse…」), because GTK builds it
  lazily, when the user first asks for it.
- A size the app's own CSS declares renders at the wrong scale.

**Why.** GTK 3 and WebKitGTK read font, DPI and scaling from GSettings, and
GTK's own dialogs read their state from it too. A missing schema is not a
fallback to defaults: `g_settings_new` on a schema the source cannot find calls
`g_error`, which aborts the process. NixOS puts only *system profile* packages'
compiled schemas on `XDG_DATA_DIRS`, so a store package that runs GTK without
adding its own schema directories reads an empty source.

Which package owns which schema decides which directory a failure needs:

| Schema | Package |
|---|---|
| `org.gtk.Settings.*` — `FileChooser`, `ColorChooser`, `Print`, `Debug`, … | `gtk3` |
| `org.gnome.desktop.*` — `org.gnome.desktop.interface` carries font name, DPI and text scaling | `gsettings-desktop-schemas` |

Read the failure for its owner. `No GSettings schemas are installed on the
system` means the source was empty, and the table says which directory was
missing for it (a file chooser needs `gtk3`). `Settings schema 'X' is not
installed` names one schema, and the table says whose directory supplies it. A
UI that renders small is the `org.gnome.desktop.interface` keys, so it wants
`gsettings-desktop-schemas`.

**Fix.** Put the schema directories the failure needs on `XDG_DATA_DIRS` in the
wrapper, using `--prefix` so the session's own entries stay reachable (schema
lookup merges every directory, so order does not decide who wins):

```nix
postFixup = ''
  # The directories are addressed as <pkg>/share/gsettings-schemas/<name>, the
  # layout glib's setup hook installs. Assert them instead of trusting the path:
  # a stale layout would leave the wrapper pointing at nothing and this fix would
  # silently do nothing.
  test -d ${gtk3}/share/gsettings-schemas/${gtk3.name}/glib-2.0/schemas
  test -d ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}/glib-2.0/schemas

  wrapProgram $out/bin/<app> \
    --prefix XDG_DATA_DIRS : ${gsettings-desktop-schemas}/share/gsettings-schemas/${gsettings-desktop-schemas.name}:${gtk3}/share/gsettings-schemas/${gtk3.name}
'';
```

Both directories are the snippet's default because both halves of Gap 1 are
common and neither is expensive, not because a failure always needs both. A
failure that names only a `gtk3` schema — the aborting file chooser above — is
fixed by the `gtk3` directory alone. When you leave one out, drop its directory
and its `test -d` line together, and say in the wrapper comment which failure
asked for the remaining one.

`gsettings-desktop-schemas` is a wrapper-only input: nothing links against it,
only its compiled schemas are used. Say so in the `buildInputs` comment so the
next reader does not delete it as unused.

## Gap 2: the webview's own HTTPS fails silently

**Symptom.** Text and layout are normal, but remote images and icons never
render.

**Why.** WebKitGTK sends network requests through GIO, and NixOS does not
provide `glib-networking` by default, so the TLS backend degrades to
`GDummyTlsBackend` and every HTTPS request fails silently.

**Match this one before adding it.** The gap exists only if the app's own page
loads remote HTTPS. A page whose remote fetches all run in the app's backend
has none: a Go or Rust backend does its own TLS and never touches
`glib-networking`, and a local `/api/…` URL is not a remote resource. Confirm a
remote `https://` resource the page itself loads — an `img`, `script`, `link` or
`fetch` — or the symptom itself.

**Fix.** Add the modules with `--suffix`, not `--set`, which would displace the
session's `GIO_EXTRA_MODULES` holding dconf's modules. GIO merges every
directory in the variable.

```nix
--suffix GIO_EXTRA_MODULES : ${glib-networking}/lib/gio/modules
```

## Gap 3: scale is forced instead of delegated

**Symptom.** A large window with a small island of content in one corner, or the
content in the wrong place entirely. Unlike Gap 1 the UI does not shrink
proportionally; the window and its contents disagree.

**Why.** `GDK_SCALE` and `GDK_DPI_SCALE` can enlarge the native window without
enlarging CSS content, which leaves a big blank window with the UI pinned in one
corner. The compositor session already knows the display scale, and every NixOS
desktop here sets it there (Umbriel passes `scale = display.scaling`).

**Fix.** Set neither variable. Let the session decide.

`GDK_BACKEND` is the other forced-choice trap, but it fails the other way: a
Wayland session where GTK picks X11/XWayland. Ask GDK which backend it chose
rather than inferring it from the process — a `libX11` mapping is not proof of
XWayland, since GTK links the X11 backend regardless of which one it uses:

```bash
GDK_DEBUG=misc <app> 2>&1 | grep 'Trying .* backend'
# Gdk-Message: ...: Trying wayland backend
```

That line comes from GDK itself, so it settles the question. Only pin the
backend when it reports X11 on a Wayland session.

## Gap 4: GPU paths the driver cannot complete

**Symptom.** The window opens white or blank, or the renderer dies mid-paint and
the window freezes on a partial frame. A dialog that uses blur or another
accelerated effect is a reliable reproducer.

**Why.** WebKitGTK's DMA-BUF renderer asks the NVIDIA proprietary driver for a
buffer format it does not provide, or a WebKit GPU worker thread asserts during
teardown. Both are driver-side defects, not packaging gaps — which is why this
one is **not** fixed in the package.

**Fix.** This belongs to the host, because "this machine has NVIDIA" is a
machine fact: the same package installs on hosts without it, and a package-level
variable would degrade their rendering for nothing. The working mitigations,
their ordering, and the measured evidence live in
`modules/hosts/mechrevo-nixos-noctalia/default.nix`. Read that comment before
adding a variable here; one of the two that used to sit there turned out to be
redundant, and the surviving one is `__NV_DISABLE_EXPLICIT_SYNC=1`.

Reach for the cheapest mitigation that holds. Each further step trades away GPU
painting — `WEBKIT_DISABLE_DMABUF_RENDERER=1` drops a faster rendering path, a
CPU-rendering setting drops GPU painting for every WebKitGTK app on the host —
so the order recorded there is the state that was measured to work, and a
variable beyond it needs its own evidence.

## Verify a fix

Rebuild and run the app, then confirm at the layer that actually changed.

- **Gap 1.** The wrapper's `XDG_DATA_DIRS` is the evidence, and this repo cannot
  read it: `/nix/store/**` is a hard stop. Two observables stand in. The
  derivation fails the build itself when either schema directory is not where
  the `test -d` lines look, and after the rebuild the schema-dependent behaviour
  works — the file chooser opens, the dialog no longer aborts. An app that
  substitutes for a missing schema gives a clean before/after: magpie logs
  `GTK has no font DPI set; using 96` only while no schema source is reachable,
  and stops once it is.
- **Gap 2.** The remote image or icon renders.
- **Gap 3.** Confirm the session's scale reaches the app and that neither
  variable is set anywhere in the tree:
  `rg 'GDK_SCALE|GDK_DPI_SCALE' --glob '!/nix/store/**'`.
- **Backend.** Run the app with `GDK_DEBUG=misc` and read the line GDK prints,
  as shown above.

Report the exact command and its output. A packaging fix that is not verified at
the layer that changed can be a no-op that looks like success.

## Stop Rules

- If the app is available in nixpkgs, use that instead of packaging a prebuilt
  binary; this skill assumes no Nix expression exists upstream.
- If you cannot name the symptom and the evidence that confirms it, stop. The
  delta goes in once the failure has been matched to it.
- If you are about to set `GDK_SCALE`, `GDK_DPI_SCALE`, or `GDK_BACKEND`, stop
  and verify the failure first — all three are guesses that trade one wrong
  rendering for another.
- If the failure only appears on one host, the fix belongs in that host's spec,
  not in the package wrapper.
- If a package fact would come from `/nix/store/**`, stop and ask. Use
  `nh search packages`, upstream release files, or the user instead.
