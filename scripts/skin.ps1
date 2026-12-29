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

function Get-CodexApp {
  $package = Get-AppxPackage OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
  if (-not $package) { throw 'The Microsoft Store version of Codex (OpenAI.Codex) is not installed.' }
  $manifest = Get-AppxPackageManifest -Package $package
  $apps = @($manifest.Package.Applications.Application | Where-Object {
    $_.Id -and $_.Executable -match '^(?:[^\\/.:]+[\\/])*ChatGPT\.exe$'
  })
  # Some Store builds register both App and Skydive for ChatGPT.exe.
  if ($apps.Count -gt 1) { $apps = @($apps | Where-Object { $_.Id -eq 'App' }) }
  if ($apps.Count -ne 1) { throw 'The installed Codex package has no unique ChatGPT.exe entry.' }
  [pscustomobject]@{
    AppId = "$($package.PackageFamilyName)!$($apps[0].Id)"
    Path = [IO.Path]::GetFullPath((Join-Path $package.InstallLocation $apps[0].Executable))
  }
}

function Get-RunningCodex {
  $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
  $candidates = @(Get-Process ChatGPT -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
  if (-not $candidates.Count) { return }
  $app = Get-CodexApp
  $candidates | Where-Object { $_.Path -eq $app.Path -and -not $_.HasExited }
}

# v0.1.0 records no watcher path. Validate its command line and start time
# rather than assuming that any process reusing a saved PID is our helper.
function Get-SkinWorker([ValidateSet('watcher','injector')]$Kind) {
  $path = if ($Kind -eq 'watcher') { $WatcherStatePath } else { $StatePath }
  if (-not (Test-Path -LiteralPath $path)) { return }
  $state = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
  $id = [int]$state."$($Kind)Pid"
  if ($id -le 0 -or -not $state.startedAt -or -not $state.port) { return }
  $process = Get-Process -Id $id -ErrorAction SilentlyContinue
  if (-not $process -or $process.SessionId -ne [Diagnostics.Process]::GetCurrentProcess().SessionId) { return }
  $age = (([datetimeoffset]$state.startedAt).UtcDateTime - $process.StartTime.ToUniversalTime()).TotalSeconds
  if ($age -lt -1 -or $age -gt 60) { return }
  $info = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -ErrorAction Stop
  if (-not $info -or $process.HasExited) { return }
  $number = [int]$state.port
  if ($Kind -eq 'watcher') {
    if ($info.Name -ne 'powershell.exe' -or
        $info.CommandLine -notmatch ('\s-File\s+"(?<file>[^"]+\\scripts\\watch\.ps1)"\s+-Port\s+' + $number + '\s*$')) { return }
    if ($state.watcherPath -and $state.watcherPath -ne $Matches.file) { return }
  } else {
    if (-not $state.projectRoot -or $info.Name -ne 'node.exe') { return }
    $script = [regex]::Escape((Join-Path $state.projectRoot 'scripts\injector.mjs'))
    if ($info.CommandLine -notmatch ('\s"' + $script + '"\s+--watch\s+--port\s+' + $number + '\s*$')) { return }
  }
  return $process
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
  [Guid("2e941141-7f97-4756-ba1d-9decde894a3d")]
  [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IApplicationActivationManager {
    [PreserveSig]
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

function Stop-RunningCodex($processes) {
  foreach ($process in $processes) {
    if ($process.MainWindowHandle -ne 0) { [void]$process.CloseMainWindow() }
  }
  if ($processes.Count -gt 0) { Start-Sleep -Seconds 2 }
  foreach ($process in $processes) {
    if (-not $process.HasExited) { Stop-Process -InputObject $process -Force -ErrorAction SilentlyContinue }
  }
  if ($processes.Count -gt 0) { Start-Sleep -Milliseconds 600 }
}

function Start-CodexWithDebugPort {
  $app = Get-CodexApp
  Add-ActivationManagerType
  [void][CodexOneClickSkin.Launcher]::Activate($app.AppId, "--remote-debugging-port=$Port --remote-debugging-address=127.0.0.1")

  $deadline = (Get-Date).AddSeconds(30)
  while (-not (Test-CodexDebugPort)) {
    if ((Get-Date) -ge $deadline) { throw "Codex did not expose its local debug port $Port within 30 seconds." }
    Start-Sleep -Milliseconds 400
  }
}

function Stop-Injector {
  if (-not (Test-Path -LiteralPath $StatePath)) { return }
  $worker = Get-SkinWorker injector
  if ($worker -and -not $worker.HasExited) {
    Stop-Process -InputObject $worker -Force
    if (-not $worker.WaitForExit(5000)) { throw 'Previous injector did not exit.' }
  }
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
  if (Get-SkinWorker watcher) { return }
  $launcher = Join-Path $PSScriptRoot 'launch-watcher.vbs'
  $wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'
  Start-Process -FilePath $wscript -ArgumentList @('//B', '//Nologo', "`"$launcher`"", "$Port") -WindowStyle Hidden
}

function Stop-Watcher {
  $worker = Get-SkinWorker watcher
  if (-not $worker) { return }
  # The old watcher reads the shared disabled marker and releases its mutex in finally.
  if (-not (Test-Path -LiteralPath $DisabledPath)) {
    'disabled' | Set-Content -LiteralPath $DisabledPath -Encoding ASCII
  }
  if (-not $worker.WaitForExit(15000)) { throw 'Previous skin watcher is still busy. Retry after it exits.' }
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
  if (-not $NoWatcher) { Remove-Item -LiteralPath $DisabledPath -Force -ErrorAction SilentlyContinue }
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

  $processes = @(Get-RunningCodex)
  $mainWindows = @($processes | Where-Object { $_.MainWindowHandle -ne 0 })
  $needsRestart = $mainWindows.Count -gt 0 -and -not (Test-CodexDebugPort)
  if ($needsRestart -and -not $RestartCodex) {
    throw 'Codex is open without the skin runtime. Close it or rerun with -RestartCodex.'
  }
  # Manual upgrades may come from another extraction directory. Only that
  # entry point may replace the watcher and redirect the saved shortcuts.
  if (-not $NoWatcher) { Stop-Watcher }
  elseif (Test-Path -LiteralPath $DisabledPath) { return }
  if ($needsRestart -and -not (Test-CodexDebugPort)) { Stop-RunningCodex $processes }
  if (-not (Test-CodexDebugPort)) { Start-CodexWithDebugPort }
  Start-Injector
  if (-not $NoWatcher) {
    if (-not $NoShortcuts) { New-Shortcuts }
    Start-Watcher
  }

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
  $injectorAlive = [bool](Get-SkinWorker injector)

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

if ($MyInvocation.InvocationName -eq '.') { return }
switch ($Command) {
  'apply'   { Apply-Skin }
  'restore' { Restore-Skin }
  'status'  { Get-SkinStatus }
}
