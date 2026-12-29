# Changelog

## 2.0.0 - 2026-12-30

- Added an interactive composer border and 39 animated bars in the existing top padding. The effect pauses offscreen and supports reduced motion.
- Added an offline preview in `examples/composer.html` and a short GIF in the README.
- Updated detection for current Codex shells, title bars, home screens and multiple voice tabs. Live checks now verify a single click-through effect per visible composer.
- Fixed upgrades that could keep the previous folder's watcher running. Applying from a new folder without `-Image` reuses the stored artwork.
- Fixed the Windows activation interface and selected the desktop entry when multiple Store entries share an executable.

## 0.1.0 - 2026-08-13

- First public release.
- Apply a Codex skin from a local image.
- Drag-and-drop launcher for Windows.
- Automatic backup, status check, live verification, and one-click restore.
- Home, task, and realtime voice layouts covered.
- No changes to `WindowsApps` or `app.asar`.
