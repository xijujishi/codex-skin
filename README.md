<h1 align="center">Codex Skin 2.0</h1>

<p align="center">
  用一张本地图片给 Windows 版 Codex 换肤。打字时，输入框也会跟着动。
</p>

<p align="center">
  <img src="examples/composer.gif" width="800" alt="鼠标移过输入框时边缘亮起，打字时顶部的音柱跟着跳动">
</p>

<p align="center">
  <a href="https://github.com/xijujishi/codex-skin/releases/latest">下载最新版</a> ·
  <a href="#一分钟换肤">一分钟换肤</a> ·
  <a href="#从旧版升级">从旧版升级</a> ·
  <a href="#恢复原界面">恢复原界面</a> ·
  <a href="#english">English</a>
</p>

> 换肤支持 Windows 10/11 上从 Microsoft Store 安装的 Codex 桌面端。脚本需要 Windows PowerShell 5.1 和带 WebSocket 的 Node.js 22+，会先在系统和 Codex 自带的运行环境里查找。

## 先试试输入框

我最早只是想给自己的 Codex 做一套皮肤。这次想让输入框也动起来，又舍不得拿聊天区的空间去放特效。

最后把 39 根小音柱放进了输入框顶部的留白里。青绿和粉色的光沿着边缘走，鼠标移到哪儿，哪儿就亮一点。点一下，光波会往两边散开。你打字的时候，音柱也跟着跳。

解压后，双击 [examples/composer.html](examples/composer.html) 就能离线试用。点右上角的开关，可以对比有无动效的区别。预览页不会启动 Codex，也不会发送文字。

正式皮肤默认开启动效。单行输入框或顶部空间不够时，只保留边缘流光。窗口隐藏后动画暂停，系统开启“减少动态效果”时显示静态装饰。音柱跟着打字节奏变化，不读取草稿内容，也不用麦克风。

用户图片只保存在本机 `%LOCALAPPDATA%\CodexOneClickSkin`。脚本不上传图片，也不会修改 `WindowsApps`、替换 Codex 可执行文件或拆改应用包。

## 一分钟换肤

1. 从 [Releases](https://github.com/xijujishi/codex-skin/releases/latest) 下载 `codex-skin-v2.0.0.zip`，解压到准备长期保留的目录。首次应用可能会重启 Codex，先等正在跑的任务结束。
2. 把 PNG、JPG、WEBP、GIF 或 BMP 图片拖到 `apply-skin.cmd` 上。
3. 等脚本检查完输入框、侧栏和背景层。桌面上的两个快捷方式可以启动皮肤或恢复原界面。

之后想换图，再拖一张进去就行。

推荐使用横图，人物或主体放在右侧，左侧留一点暗色空间。这样标题和输入区不容易压住主体。单张图片上限为 25 MB。

<details>
<summary>看看示例壁纸</summary>

![仓库自带的原创示例壁纸](examples/demo-art.png)

</details>

## 从旧版升级

用过 v0.1.0，想保留原来的图？等手头的任务结束后退出 Codex，在新版解压目录里打开 PowerShell，执行下面这条命令。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\skin.ps1 apply
```

脚本会沿用本机保存的图片，把启动和恢复快捷方式指向新目录。确认新版能正常启动后，再移走旧目录。想顺便换图，直接按上面的拖图步骤操作即可。

## 把图片交给 Codex

把仓库链接和图片发给 Codex，附上这段话。

```text
请安装这个仓库里的 codex-one-click-skin，使用我上传的图片给 Codex 换肤。
应用后运行状态验证。保留 WindowsApps 和官方应用文件原样。
```

仓库里的 [SKILL.md](SKILL.md) 写了安装、换图、验证和恢复流程。

手动安装用这条命令，把图片路径换成自己的。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\skin.ps1 apply `
  -Image "C:\Pictures\my-skin.png" `
  -RestartCodex
```

在普通对话页打开输入框后，运行状态检查。

```powershell
.\scripts\skin.ps1 status
```

成功时能看到这几个字段。

```json
{
  "installed": true,
  "injectorAlive": true,
  "verified": true
}
```

## 恢复原界面

双击桌面的 `Codex - Restore Original`，或者在解压目录执行下面的命令。

```powershell
.\scripts\skin.ps1 restore
```

要一起清理皮肤图片副本、快捷方式和自启动项，可以加上 `-Uninstall`。

```powershell
.\scripts\skin.ps1 restore -Uninstall
```

恢复操作不会删除你最初提供的图片。

## 为什么不直接改 app.asar

直接替换应用文件会给 Store 更新、应用签名和恢复带来麻烦。脚本通过绑定在 `127.0.0.1` 的 Chromium DevTools Protocol 加载皮肤。这个调试端口只供本机使用，请勿转发。

- 官方安装目录保持原样。
- 守护程序会在 Codex 重开时尝试恢复皮肤。缺少启动参数时，可能会重新启动应用。
- 装饰层固定为 `pointer-events: none`，原生按钮和输入框仍可操作。
- 脚本会检查可见输入框上的动效层是否只有一层，能否让鼠标点击穿过。

这个方案依赖 Codex 当前的前端结构。大版本更新后如果页面结构变化，请提交 Issue，并附上脱敏后的错误信息，不要上传账号数据或私人图片。

## 项目结构

```text
assets/composer.js      输入框动效，预览页和正式皮肤共用
examples/composer.html  离线预览页
scripts/skin.ps1        apply / status / restore 主入口
scripts/injector.mjs    本地 CDP 注入与验证
scripts/watch.ps1       应用重开后的自动恢复
tests/smoke.ps1         脚本、动效加载和升级检查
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
- Version 2.0 adds a pointer-responsive border and 39 small bars that react to typing. No microphone or draft access is needed for the effect.
- Open `examples/composer.html` in the extracted folder to try it offline. The animation respects reduced motion.
- To keep your existing wallpaper, close Codex after active tasks finish and run `.\scripts\skin.ps1 apply` from the new folder.
- Includes live verification and one-command restore.

To apply your own image, run the following command.

```powershell
.\scripts\skin.ps1 apply -Image "C:\Pictures\skin.png" -RestartCodex
```

To restore the original interface, run this command.

```powershell
.\scripts\skin.ps1 restore
```

## License

[MIT](LICENSE). The license covers this repository's code and original demo asset. It does not grant rights to user-supplied artwork or to Codex itself.
