<p align="center">
  <img src="examples/demo-art.png" width="860" alt="Codex Skin original demo artwork">
</p>

<h1 align="center">Codex Skin</h1>

<p align="center">
  给 Windows 版 Codex 换一张图，也换一整套界面。可恢复，不改官方安装文件。
</p>

<p align="center">
  <a href="#一分钟换肤">一分钟换肤</a> ·
  <a href="#把图片交给-codex">交给 Codex 安装</a> ·
  <a href="#恢复原界面">恢复原界面</a> ·
  <a href="#english">English</a>
</p>

> 当前版本只支持 Windows 10/11 上从 Microsoft Store 安装的 Codex 桌面端。

## 它做了什么

我最早只是想给自己的 Codex 做一套皮肤。真做起来，几段 CSS 很快就写完了，后面全是细活。应用升级后还能用，语音页不能丢样式，输入框不能被挡住，还得随时能退回原样。

我把这套流程收成了四步：

- 拖进一张本地图片，脚本会生成皮肤并立即应用。
- Codex 重开或升级后，皮肤会自动重新挂载。
- 状态检查会确认侧栏、输入框和装饰层是否正常。
- 想退回去，运行一条命令即可。

用户图片只保存在本机 `%LOCALAPPDATA%\CodexOneClickSkin`。脚本不上传图片，也不会修改 `WindowsApps`、替换 Codex 可执行文件或拆改应用包。

## 一分钟换肤

1. 从 [Releases](https://github.com/xijujishi/codex-skin/releases) 下载并解压最新版。
2. 把 PNG、JPG、WEBP、GIF 或 BMP 图片拖到 `apply-skin.cmd` 上。
3. Codex 会重启一次。验证通过后，桌面会出现启动和恢复快捷方式。

之后想换图，再拖一张进去就行。

推荐使用横图，人物或主体放在右侧，左侧留一点暗色空间。这样标题和输入区不容易压住主体。单张图片上限为 25 MB。

## 把图片交给 Codex

把这个仓库链接和图片发给 Codex，然后说：

```text
请安装这个仓库里的 codex-one-click-skin，使用我上传的图片给 Codex 换肤。
应用后运行状态验证；不要修改 WindowsApps 或官方应用文件。
```

仓库里的 [SKILL.md](SKILL.md) 已写好安装、换图、验证和恢复流程。模型只需要拿到图片的本地路径，就能完成剩下的步骤。

也可以手动运行：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\skin.ps1 apply `
  -Image "C:\Pictures\my-skin.png" `
  -RestartCodex
```

检查状态：

```powershell
.\scripts\skin.ps1 status
```

成功时会返回：

```json
{
  "installed": true,
  "injectorAlive": true,
  "verified": true
}
```

## 恢复原界面

双击桌面的 `Codex - Restore Original`，或者运行：

```powershell
.\scripts\skin.ps1 restore
```

如果连本地皮肤图片、快捷方式和自启动项也一起清理：

```powershell
.\scripts\skin.ps1 restore -Uninstall
```

恢复操作不会删除你最初提供的图片。

## 为什么不直接改 app.asar

直接替换应用文件看起来省事，但 Store 更新、应用签名和恢复都会变得麻烦。这套方案只在 Codex 启动时，通过绑定在 `127.0.0.1` 的 Chromium DevTools Protocol 注入视觉层：

- 官方安装目录保持原样。
- Codex 任务、登录状态、设置、插件和桌宠不受影响。
- 装饰层固定为 `pointer-events: none`，原生按钮和输入框仍可操作。
- DOM 变化导致验证失败时，脚本会报错，不会假装成功。

这个方案依赖 Codex 当前的前端结构。大版本更新后如果页面结构变化，请提交 Issue，并附上脱敏后的错误信息，不要上传账号数据或私人图片。

## 项目结构

```text
assets/                 通用视觉层，不含私人角色素材
scripts/skin.ps1        apply / status / restore 主入口
scripts/injector.mjs    本地 CDP 注入与验证
scripts/watch.ps1       应用重开后的自动恢复
tests/smoke.ps1         PowerShell 与 Node 静态检查
SKILL.md                交给 Codex 使用的完整流程
```

## 开发与测试

```powershell
.\tests\smoke.ps1
```

Demo 图是为本项目生成的原创角色，仅用于展示和测试。你可以替换它，但请只使用自己拥有权利的图片。

## English

Codex Skin applies a reversible full-interface skin to the Microsoft Store build of Codex for Windows. Give it one local image, drag that image onto `apply-skin.cmd`, and the launcher handles the rest.

- Windows 10/11 and the Microsoft Store `OpenAI.Codex` package.
- PNG, JPG, JPEG, WEBP, GIF, or BMP, up to 25 MB.
- User artwork stays under `%LOCALAPPDATA%\CodexOneClickSkin`.
- The script leaves `WindowsApps` and the Codex application bundle untouched. It never uploads artwork.
- Covers the home screen, normal tasks, and the realtime voice layout.
- Includes live verification and one-command restore.

Manual apply:

```powershell
.\scripts\skin.ps1 apply -Image "C:\Pictures\skin.png" -RestartCodex
```

Restore:

```powershell
.\scripts\skin.ps1 restore
```

## License

[MIT](LICENSE). The license covers this repository's code and original demo asset. It does not grant rights to user-supplied artwork or to Codex itself.
