# Contributing

Bug reports and compatibility fixes are welcome.

Before opening a pull request:

```powershell
./tests/smoke.ps1
```

Keep these boundaries intact:

- Do not add Codex executables, Store package files, or unpacked app code.
- Do not commit personal artwork unless you own it and explicitly license it for the repository.
- Do not expose the DevTools port beyond `127.0.0.1`.
- Keep decorative elements non-interactive so Codex controls remain usable.
- Preserve the one-command restore path.
