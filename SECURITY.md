# Security

The launcher starts Codex with a Chromium DevTools Protocol port bound to
`127.0.0.1`. It never intentionally exposes that port to the local network.

- Do not forward the configured port or bind it to a LAN address.
- Only use artwork you are allowed to use.
- User artwork remains under `%LOCALAPPDATA%\CodexOneClickSkin`.
- The project does not modify files under `WindowsApps` and does not replace
  Codex application bundles.

To report a security issue, open a GitHub issue without including secrets,
private images, local paths, or account data.
