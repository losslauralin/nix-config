---
name: gtk-wayland-nvidia
description: Troubleshoot GTK and WebKitGTK/Tauri display, scaling, Wayland backend, white-window, and NVIDIA GPU crash/freeze issues in this NixOS config. Use when a GTK/WebKitGTK app renders at the wrong scale, falls back to XWayland, opens white, or freezes/crashes mid-paint on Wayland + NVIDIA.
---

# GTK / WebKitGTK on Wayland + NVIDIA

Pitfalls specific to Wayland compositors (Umbriel) and the NVIDIA proprietary driver in this NixOS config.

## Scaling and Wayland backend

- **Never force `GDK_SCALE` or `GDK_DPI_SCALE`.** They enlarge the native window without scaling CSS content, leaving content pinned in a corner. Let the compositor scale (`display.scaling` in Umbriel).
- **Verify the backend before setting `GDK_BACKEND`.** A `libX11` mapping is not proof of XWayland (GTK links X11 regardless). Ask GDK directly:
  ```bash
  GDK_DEBUG=misc <app> 2>&1 | grep 'Trying .* backend'
  # Gdk-Message: ...: Trying wayland backend
  ```
  Only override `GDK_BACKEND` when this confirms X11 on a Wayland session.

## NVIDIA + Wayland WebKitGTK crashes / white windows

Symptoms: white/blank window, Wayland `Error 71 (Protocol error)`, or mid-paint freeze / `SkiaGPUWorker` teardown `SIGSEGV` (reliably triggered by dialogs with blur or accelerated effects).

- **Host fact, never `pkgs/`.** GPU/WebKit driver mitigations belong in `modules/hosts/mechrevo-nixos-noctalia/default.nix` (`environment.sessionVariables`), not in package wrappers — other hosts without NVIDIA must not pay the rendering penalty.
- **Check GStreamer first for white screens.** Missing media plugins (`desktop._.platform._.gstreamer`) also cause Tauri/WebKitGTK white screens and GLib `CRITICAL` logs; do not misdiagnose that as an NVIDIA bug.
- **Escalation ladder (stop at the cheapest step that holds):**
  1. `__NV_DISABLE_EXPLICIT_SYNC=1` — keeps GPU acceleration; measured on this host to fix both Wayland Error 71 and the `SkiaGPUWorker` teardown `SIGSEGV` (`WEBKIT_SKIA_ENABLE_CPU_RENDERING=1` proved redundant once explicit sync is disabled).
  2. `WEBKIT_DISABLE_DMABUF_RENDERER=1` — only if step 1 fails; drops the faster DMA-BUF path.
  3. CPU rendering fallback — last resort; disables GPU painting for every WebKitGTK app on the host.
