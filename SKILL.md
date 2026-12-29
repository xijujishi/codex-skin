---
name: codex-one-click-skin
description: Apply, replace, verify, or restore a reversible custom skin for the Windows Codex desktop app from one user-provided image. Use when the user asks to change the Codex background, create a Codex skin, install this repository, replace an existing skin, or return Codex to its original appearance.
---

# Codex one-click skin

Use the scripts in this repository to apply a local image as a full Codex
desktop skin. The implementation launches the official Microsoft Store Codex
package with a loopback-only DevTools port and injects a reversible visual
layer at runtime.

## Requirements

- Windows 10 or 11.
- The Microsoft Store version of Codex (`OpenAI.Codex`).
- A local PNG, JPG, JPEG, WEBP, GIF, or BMP file supplied by the user.
- Windows PowerShell 5.1 and Node.js 22+ with built-in WebSocket support.

## Preview and upgrade

Open `examples/composer.html` locally to try the animated composer without
launching Codex. The preview switch only affects the example page.

To keep the wallpaper from a previous release, wait for active tasks to finish,
close Codex and run `scripts/skin.ps1 apply` in the new folder without
`-Image`. Keep this folder in place so the shortcuts continue to work.
Verify with a normal conversation and its composer visible.

## Apply

1. Confirm the user owns or may use the supplied image.
2. Resolve the image to an absolute local path.
3. Run:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/skin.ps1 apply -Image "C:\absolute\image.png" -RestartCodex
   ```

4. Run `scripts/skin.ps1 status` and require `verified: true` before reporting
   success.
5. Tell the user the skin is local-only and that the original Codex files were
   not replaced.

Do not use `-RestartCodex` unless the user asked to apply the skin now or has
otherwise authorized restarting the currently open Codex window.

## Replace

Run the same `apply` command with the new image. The runtime keeps one active
artwork copy and replaces it atomically.

## Restore

Run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/skin.ps1 restore
```

Add `-Uninstall` only when the user also wants startup integration, shortcuts,
and local skin state removed. Restore must not delete the user's source image.

## Guardrails

- Never modify, take ownership of, or copy files from `WindowsApps`.
- Never patch or redistribute Codex `app.asar`, executables, or official assets.
- Never upload the user's artwork.
- Keep the DevTools endpoint on `127.0.0.1`.
- Preserve Codex tasks, authentication, settings, pets, plugins, and extensions.
- Decorative layers must keep `pointer-events: none`; native controls stay live.
- If Codex changes its DOM and verification fails, report the incompatibility
  instead of claiming the skin works.
