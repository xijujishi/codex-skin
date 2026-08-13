[CmdletBinding()]
param(
  [Parameter(Position = 0)]
  [ValidateSet('apply', 'restore', 'status')]
  [string]$Command = 'status',

  [string]$Image,
  [int]$Port = 9335,
  [switch]$RestartCodex,
  [switch]$Uninstall,
  [Parameter(DontShow)]
  [switch]$NoWatcher,
  [Parameter(DontShow)]
  [switch]$NoShortcuts,
  [string]$Screenshot,
  [Parameter(DontShow)]
  [string]$RuntimeRootOverride
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$RuntimeRoot = if ($RuntimeRootOverride) {
  [System.IO.Path]::GetFullPath($RuntimeRootOverride)
} else {
  Join-Path $env:LOCALAPPDATA 'CodexOneClickSkin'
}
$StatePath = Join-Path $RuntimeRoot 'state.json'
$SettingsPath = Join-Path $RuntimeRoot 'settings.json'
$ArtworkPath = Join-Path $RuntimeRoot 'artwork.bin'
$DisabledPath = Join-Path $RuntimeRoot 'disabled'
$WatcherStatePath = Join-Path $RuntimeRoot 'watcher.json'
$InjectorPath = Join-Path $PSScriptRoot 'injector.mjs'

function Write-Json($Value) {
  $Value | ConvertTo-Json -Depth 8
}

function Get-NodeRuntime {
  $candidates = @()
  $command = Get-Command node -ErrorAction SilentlyContinue
  if ($command) { $candidates += $command.Source }

  $bundledRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\runtimes'
  if (Test-Path -LiteralPath $bundledRoot) {
    $candidates += @(Get-ChildItem -LiteralPath $bundledRoot -Filter node.exe -Recurse -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending | Select-Object -ExpandProperty FullName)
  }

  foreach ($candidate in @($candidates | Where-Object { $_ } | Select-Object -Unique)) {
    & $candidate -e "process.exit(typeof WebSocket === 'function' ? 0 : 1)" 2>$null
    if ($LASTEXITCODE -eq 0) { return $candidate }
  }
  throw 'No Node.js runtime with built-in WebSocket support was found. Install Node.js 22+ or update Codex.'
}

function Test-CodexDebugPort {
  try {
    $targets = Invoke-RestMethod "http://127.0.0.1:$Port/json/list" -TimeoutSec 1
    return [bool]($targets | Where-Object { $_.type -eq 'page' -and $_.url -like 'app://*' })
  } catch {
    return $false
  }
}

function Add-ActivationManagerType {
  if ('CodexOneClickSkin.ApplicationActivationManager' -as [type]) { return }
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace CodexOneClickSkin {
  [Flags]
  public enum ActivateOptions { None = 0 }

  [ComImport]
  [Guid("2e941141-7f97-4756-ba1d-9decde8943d")]
  [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IApplicationActivationManager {
    int ActivateApplication(
      [MarshalAs(UnmanagedType.LPWStr)] string appUserModelId,
      [MarshalAs(UnmanagedType.LPWStr)] string arguments,
      ActivateOptions options,
      out uint processId);
    int ActivateForFile(IntPtr appUserModelId, IntPtr itemArray, IntPtr verb, out uint processId);
    int ActivateForProtocol(IntPtr appUserModelId, IntPtr itemArray, out uint processId);
  }

  [ComImport]
  [Guid("45BA127D-10A8-46EA-8AB7-56EA9078943C")]
  public class ApplicationActivationManager { }

  public static class Launcher {
    public static uint Activate(string appUserModelId, string arguments) {
      var manager = (IApplicationActivationManager)new ApplicationActivationManager();
      uint processId;
      int result = manager.ActivateApplication(appUserModelId, arguments, ActivateOptions.None, out processId);
      if (result < 0) Marshal.ThrowExceptionForHR(result);
      return processId;
    }
  }
}
'@
}

function Stop-RunningCodex {
  $processes = @(Get-Process ChatGPT -ErrorAction SilentlyContinue)
  foreach ($process in $processes) {
    if ($process.MainWindowHandle -ne 0) { [void]$process.CloseMainWindow() }
  }
  if ($processes.Count -gt 0) { Start-Sleep -Seconds 2 }
  foreach ($process in $processes) {
    if (-not $process.HasExited) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
  }
  if ($processes.Count -gt 0) { Start-Sleep -Milliseconds 600 }
}

function Start-CodexWithDebugPort {
  $package = Get-AppxPackage OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
  if (-not $package) { throw 'The Microsoft Store version of Codex (OpenAI.Codex) is not installed.' }
  Add-ActivationManagerType
  $appUserModelId = "$($package.PackageFamilyName)!App"
  [void][CodexOneClickSkin.Launcher]::Activate($appUserModelId, "--remote-debugging-port=$Port")

  $deadline = (Get-Date).AddSeconds(30)
  while (-not (Test-CodexDebugPort)) {
    if ((Get-Date) -ge $deadline) { throw "Codex did not expose its local debug port $Port within 30 seconds." }
    Start-Sleep -Milliseconds 400
  }
}

function Stop-Injector {
  if (-not (Test-Path -LiteralPath $StatePath)) { return }
  try {
    $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($state.injectorPid) {
      Stop-Process -Id ([int]$state.injectorPid) -Force -ErrorAction SilentlyContinue
    }
  } catch {}
  Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
}

function New-Shortcuts {
  $shell = New-Object -ComObject WScript.Shell
  $powershell = (Get-Command powershell.exe).Source
  $desktop = [Environment]::GetFolderPath('Desktop')
  $startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
  $scriptPath = $PSCommandPath

  foreach ($folder in @($desktop, $startMenu)) {
    $shortcut = $shell.CreateShortcut((Join-Path $folder 'Codex - Custom Skin.lnk'))
    $shortcut.TargetPath = $powershell
    $shortcut.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" apply -Port $Port -RestartCodex"
    $shortcut.WorkingDirectory = $ProjectRoot
    $shortcut.Description = 'Launch Codex with your local custom skin'
    $shortcut.Save()
  }

  $restore = $shell.CreateShortcut((Join-Path $desktop 'Codex - Restore Original.lnk'))
  $restore.TargetPath = $powershell
  $restore.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`" restore -Port $Port"
  $restore.WorkingDirectory = $ProjectRoot
  $restore.Description = 'Remove the live Codex custom skin'
  $restore.Save()

  $startup = [Environment]::GetFolderPath('Startup')
  $watcherLauncher = Join-Path $PSScriptRoot 'launch-watcher.vbs'
  $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
  $auto = $shell.CreateShortcut((Join-Path $startup 'Codex Custom Skin Auto.lnk'))
  $auto.TargetPath = $wscript
  $auto.Arguments = "//B //Nologo `"$watcherLauncher`" $Port"
  $auto.WorkingDirectory = $ProjectRoot
  $auto.WindowStyle = 7
  $auto.Description = 'Keep the local Codex skin active after app restarts'
  $auto.Save()
}

function Start-Watcher {
  if (Test-Path -LiteralPath $WatcherStatePath) {
    try {
      $watcherState = Get-Content -LiteralPath $WatcherStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
      if (Get-Process -Id ([int]$watcherState.watcherPid) -ErrorAction SilentlyContinue) { return }
    } catch {}
  }
  $launcher = Join-Path $PSScriptRoot 'launch-watcher.vbs'
  $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
  Start-Process -FilePath $wscript -ArgumentList @('//B', '//Nologo', "`"$launcher`"", "$Port") -WindowStyle Hidden
}

function Stop-Watcher {
  if (-not (Test-Path -LiteralPath $WatcherStatePath)) { return }
  try {
    $watcherState = Get-Content -LiteralPath $WatcherStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($watcherState.watcherPid) {
      Stop-Process -Id ([int]$watcherState.watcherPid) -Force -ErrorAction SilentlyContinue
    }
  } catch {}
  Remove-Item -LiteralPath $WatcherStatePath -Force -ErrorAction SilentlyContinue
}

function Remove-Shortcuts {
  @(
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Codex - Custom Skin.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Codex - Restore Original.lnk'),
    (Join-Path (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs') 'Codex - Custom Skin.lnk')
    (Join-Path ([Environment]::GetFolderPath('Startup')) 'Codex Custom Skin Auto.lnk')
  ) | ForEach-Object { Remove-Item -LiteralPath $_ -Force -ErrorAction SilentlyContinue }
}

function Get-MimeType([string]$Path) {
  switch ([System.IO.Path]::GetExtension($Path).ToLowerInvariant()) {
    '.png'  { return 'image/png' }
    '.jpg'  { return 'image/jpeg' }
    '.jpeg' { return 'image/jpeg' }
    '.webp' { return 'image/webp' }
    '.gif'  { return 'image/gif' }
    '.bmp'  { return 'image/bmp' }
    default { throw 'Supported image formats: PNG, JPG, JPEG, WEBP, GIF, and BMP.' }
  }
}

function Save-Artwork([string]$SourcePath) {
  $resolved = (Resolve-Path -LiteralPath $SourcePath).Path
  $item = Get-Item -LiteralPath $resolved
  if ($item.PSIsContainer) { throw 'The image path points to a directory.' }
  if ($item.Length -gt 25MB) { throw 'The image is larger than 25 MB. Resize it before applying the skin.' }
  $mimeType = Get-MimeType $resolved

  New-Item -ItemType Directory -Force -Path $RuntimeRoot | Out-Null
  $temporary = Join-Path $RuntimeRoot ("artwork-{0}.tmp" -f [guid]::NewGuid().ToString('N'))
  Copy-Item -LiteralPath $resolved -Destination $temporary
  Move-Item -LiteralPath $temporary -Destination $ArtworkPath -Force

  @{
    version = 1
    mimeType = $mimeType
    sourceName = $item.Name
    sourceBytes = $item.Length
    appliedAt = (Get-Date).ToString('o')
  } | ConvertTo-Json | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
}

function Start-Injector {
  $node = Get-NodeRuntime
  Stop-Injector
  Remove-Item -LiteralPath $DisabledPath -Force -ErrorAction SilentlyContinue
  $stdout = Join-Path $RuntimeRoot 'injector.log'
  $stderr = Join-Path $RuntimeRoot 'injector-error.log'
  $previousRuntime = $env:CODEX_SKIN_RUNTIME
  $env:CODEX_SKIN_RUNTIME = $RuntimeRoot
  try {
    $arguments = @("`"$InjectorPath`"", '--watch', '--port', "$Port")
    $process = Start-Process -FilePath $node -ArgumentList $arguments -WindowStyle Hidden -PassThru `
      -RedirectStandardOutput $stdout -RedirectStandardError $stderr
  } finally {
    $env:CODEX_SKIN_RUNTIME = $previousRuntime
  }

  @{
    version = 1
    port = $Port
    injectorPid = $process.Id
    startedAt = (Get-Date).ToString('o')
    projectRoot = $ProjectRoot
  } | ConvertTo-Json | Set-Content -LiteralPath $StatePath -Encoding UTF8
}

function Invoke-Verify {
  $node = Get-NodeRuntime
  $arguments = @($InjectorPath, '--verify', '--port', "$Port", '--timeout-ms', '5000')
  if ($Screenshot) { $arguments += @('--screenshot', $Screenshot) }
  & $node @arguments
  return $LASTEXITCODE
}

function Apply-Skin {
  if ($Image) {
    Save-Artwork $Image
  } elseif (-not (Test-Path -LiteralPath $ArtworkPath) -or -not (Test-Path -LiteralPath $SettingsPath)) {
    throw 'No image is installed. Pass -Image with an absolute local image path.'
  }

  $mainWindows = @(Get-Process ChatGPT -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
  if (-not (Test-CodexDebugPort) -and $mainWindows.Count -gt 0) {
    if (-not $RestartCodex) {
      throw 'Codex is open without the skin runtime. Close it or rerun with -RestartCodex.'
    }
    Stop-RunningCodex
  }
  if (-not (Test-CodexDebugPort)) { Start-CodexWithDebugPort }

  Start-Injector
  if (-not $NoShortcuts) { New-Shortcuts }
  if (-not $NoWatcher) { Start-Watcher }

  $verified = $false
  for ($attempt = 0; $attempt -lt 35; $attempt++) {
    Start-Sleep -Milliseconds 600
    $node = Get-NodeRuntime
    & $node $InjectorPath --verify --port $Port --timeout-ms 3000 *> $null
    if ($LASTEXITCODE -eq 0) { $verified = $true; break }
  }
  if (-not $verified) {
    throw "The skin started but verification failed. Check $RuntimeRoot\injector-error.log."
  }

  Write-Json @{
    ok = $true
    command = 'apply'
    verified = $true
    localOnly = $true
    runtimeRoot = $RuntimeRoot
    port = $Port
  }
}

function Restore-Skin {
  New-Item -ItemType Directory -Force -Path $RuntimeRoot | Out-Null
  'disabled' | Set-Content -LiteralPath $DisabledPath -Encoding ASCII
  Stop-Watcher
  Stop-Injector

  if (Test-CodexDebugPort) {
    try {
      $node = Get-NodeRuntime
      & $node $InjectorPath --remove --port $Port --timeout-ms 3000 *> $null
    } catch {}
  }

  if ($Uninstall) {
    Remove-Shortcuts
    Remove-Item -LiteralPath $SettingsPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $ArtworkPath -Force -ErrorAction SilentlyContinue
  }

  Write-Json @{
    ok = $true
    command = 'restore'
    liveSkinRemoved = $true
    uninstalled = [bool]$Uninstall
  }
}

function Get-SkinStatus {
  $installed = (Test-Path -LiteralPath $ArtworkPath) -and (Test-Path -LiteralPath $SettingsPath)
  $debugReady = Test-CodexDebugPort
  $injectorAlive = $false
  if (Test-Path -LiteralPath $StatePath) {
    try {
      $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
      $injectorAlive = [bool](Get-Process -Id ([int]$state.injectorPid) -ErrorAction SilentlyContinue)
    } catch {}
  }

  $verified = $false
  if ($debugReady -and $injectorAlive) {
    try {
      $node = Get-NodeRuntime
      & $node $InjectorPath --verify --port $Port --timeout-ms 3000 *> $null
      $verified = $LASTEXITCODE -eq 0
    } catch {}
  }

  Write-Json @{
    ok = $true
    command = 'status'
    installed = $installed
    debugReady = $debugReady
    injectorAlive = $injectorAlive
    verified = $verified
    runtimeRoot = $RuntimeRoot
    port = $Port
  }
}

switch ($Command) {
  'apply'   { Apply-Skin }
  'restore' { Restore-Skin }
  'status'  { Get-SkinStatus }
}
