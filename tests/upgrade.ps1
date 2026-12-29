# Offline only. No worker, desktop, filesystem state or Store package is changed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\scripts\skin.ps1') -RuntimeRootOverride $PSScriptRoot

function Assert-Upgrade([bool]$ok, [string]$message) {
  if (-not $ok) { throw "Upgrade check failed: $message" }
}

# Compile the Windows bridge without activating any application.
Add-ActivationManagerType
Assert-Upgrade ([CodexOneClickSkin.IApplicationActivationManager].GUID -eq
  [guid]'2e941141-7f97-4756-ba1d-9decde894a3d') 'Windows activation interface'

$session = [Diagnostics.Process]::GetCurrentProcess().SessionId
$packagePath = Join-Path $PSScriptRoot 'Example Package'
function Get-AppxPackage {
  [pscustomobject]@{ Version='1.0'; InstallLocation=$packagePath; PackageFamilyName='OpenAI.Codex_example' }
}
function Get-AppxPackageManifest {
  @{ Package=@{ Applications=@{ Application=@(
    @{ Id='App'; Executable='app\Helper.exe' },
    @{ Id='Desktop'; Executable='app\ChatGPT.exe' }
  ) } } }
}
$app = Get-CodexApp
Assert-Upgrade ($app.AppId -eq 'OpenAI.Codex_example!Desktop') 'manifest app ID'
function Get-AppxPackageManifest {
  @{ Package=@{ Applications=@{ Application=@(
    @{ Id='Skydive'; Executable='app/ChatGPT.exe' },
    @{ Id='App'; Executable='app/ChatGPT.exe' }
  ) } } }
}
$app = Get-CodexApp
Assert-Upgrade ($app.AppId -eq 'OpenAI.Codex_example!App') 'prefer App when Skydive shares the executable'

$clock = Get-Date
$worker = [pscustomobject]@{ Id=42; StartTime=$clock; SessionId=$session; HasExited=$false }
$oldRoot = Join-Path $PSScriptRoot 'v0.1.0 old'
$watcherScript = Join-Path $oldRoot 'scripts\watch.ps1'
$injectorScript = Join-Path $oldRoot 'scripts\injector.mjs'
$watcher = @{ watcherPid=42; port=9335; startedAt=$clock.ToString('o') }
$injector = @{ injectorPid=42; port=9335; startedAt=$clock.ToString('o'); projectRoot=$oldRoot }
$info = @{ Name='powershell.exe'; CommandLine=('powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}" -Port 9335' -f $watcherScript) }
function Get-CimInstance { $info }
function Get-Process($Name, $Id) {
  if ($Id -eq 42) { return $worker }
  if ($Name -eq 'ChatGPT') {
    @{ Id=7; SessionId=$session; Path=$app.Path; HasExited=$false }
    @{ Id=8; SessionId=$session; Path='Other\ChatGPT.exe'; HasExited=$false }
    @{ Id=9; SessionId=($session+1); Path=$app.Path; HasExited=$false }
  }
}
function Test-Path($LiteralPath) { $LiteralPath -ne $DisabledPath -or $trace.disabled }
function Get-Content($LiteralPath) {
  if ($LiteralPath -eq $WatcherStatePath) { return ($watcher | ConvertTo-Json) }
  if ($LiteralPath -eq $StatePath) { return ($injector | ConvertTo-Json) }
  throw 'Unexpected read'
}
function Set-Content($LiteralPath) {
  if ($LiteralPath -ne $DisabledPath) { throw 'Unexpected write' }
  $trace.disabled = $true
}
function Stop-Process { throw 'Unexpected process stop' }
function Start-Process { throw 'Unexpected process start' }
function Remove-Item { throw 'Unexpected file removal' }
$trace = @{ disabled=$false }
Assert-Upgrade (@(Get-RunningCodex).Count -eq 1 -and (Get-RunningCodex).Id -eq 7) 'package and session filter'
Assert-Upgrade ((Get-SkinWorker watcher).Id -eq 42) 'v0.1.0 watcher with quoted path'
$watcher.watcherPath = Join-Path $PSScriptRoot 'scripts\watch.ps1'
Assert-Upgrade (-not (Get-SkinWorker watcher)) 'mismatched watcher path'
$watcher.watcherPath = $watcherScript
$worker.StartTime = $clock.AddMinutes(3)
Assert-Upgrade (-not (Get-SkinWorker watcher)) 'reused PID'
$worker.StartTime = $clock
$worker | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { param($timeout) return $trace.disabled }
Stop-Watcher
Assert-Upgrade $trace.disabled 'graceful shutdown marker before waiting'
$info.Name = 'node.exe'
$info.CommandLine = '"node.exe" "{0}" --watch --port 9335' -f $injectorScript
Assert-Upgrade ((Get-SkinWorker injector).Id -eq 42) 'v0.1.0 injector'
$info.CommandLine += ' --extra'
Assert-Upgrade (-not (Get-SkinWorker injector)) 'unrelated node process'

# Exercise the real apply code with every external operation replaced.
function Test-CodexDebugPort { $true }
function Get-NodeRuntime { 'Test-FakeVerify' }
function Test-FakeVerify { $script:LASTEXITCODE = 0 }
function Start-Sleep {}
function Save-Artwork { throw 'Upgrade should preserve artwork' }
function Stop-RunningCodex { throw 'Unexpected restart' }
function Start-CodexWithDebugPort { throw 'Unexpected launch' }
function Stop-Watcher { $trace.events += 'stop' }
function Start-Injector { $trace.events += 'apply' }
function New-Shortcuts { $trace.events += 'shortcuts' }
function Start-Watcher { $trace.events += 'start' }
$trace = @{ events=@(); disabled=$false }
Apply-Skin | Out-Null
Assert-Upgrade (($trace.events -join ',') -eq 'stop,apply,shortcuts,start') 'manual upgrade order'
$trace.events = @()
$NoWatcher = $true
Apply-Skin | Out-Null
Assert-Upgrade (($trace.events -join ',') -eq 'apply') 'watcher never replaces itself or redirects shortcuts'
$trace.disabled = $true
$trace.events = @()
Apply-Skin | Out-Null
Assert-Upgrade ($trace.events.Count -eq 0) 'do not restart a disabled runtime'
Write-Host 'Upgrade checks passed.'
