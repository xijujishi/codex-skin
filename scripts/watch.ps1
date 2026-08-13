[CmdletBinding()]
param(
  [int]$Port = 9335,
  [int]$PollSeconds = 3
)

$ErrorActionPreference = 'Stop'
$RuntimeRoot = Join-Path $env:LOCALAPPDATA 'CodexOneClickSkin'
$StatePath = Join-Path $RuntimeRoot 'state.json'
$WatcherStatePath = Join-Path $RuntimeRoot 'watcher.json'
$DisabledPath = Join-Path $RuntimeRoot 'disabled'
$LogPath = Join-Path $RuntimeRoot 'watcher.log'
$SkinScript = Join-Path $PSScriptRoot 'skin.ps1'
New-Item -ItemType Directory -Force -Path $RuntimeRoot | Out-Null

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\CodexOneClickSkinWatcher', [ref]$createdNew)
if (-not $createdNew) { $mutex.Dispose(); exit 0 }

function Write-Log([string]$Message) {
  $line = "[$((Get-Date).ToString('s'))] $Message`r`n"
  [System.IO.File]::AppendAllText($LogPath, $line, (New-Object System.Text.UTF8Encoding($false)))
}

function Test-DebugPort {
  try {
    $targets = Invoke-RestMethod "http://127.0.0.1:$Port/json/list" -TimeoutSec 1
    return [bool]($targets | Where-Object { $_.type -eq 'page' -and $_.url -like 'app://*' })
  } catch { return $false }
}

function Test-InjectorAlive {
  if (-not (Test-Path -LiteralPath $StatePath)) { return $false }
  try {
    $state = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json
    return [bool](Get-Process -Id ([int]$state.injectorPid) -ErrorAction SilentlyContinue)
  } catch { return $false }
}

try {
  @{ watcherPid = $PID; port = $Port; startedAt = (Get-Date).ToString('o') } |
    ConvertTo-Json | Set-Content -LiteralPath $WatcherStatePath -Encoding UTF8
  Write-Log "Watcher started on port $Port."

  while (-not (Test-Path -LiteralPath $DisabledPath)) {
    try {
      $windows = @(Get-Process ChatGPT -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 })
      if ($windows.Count -gt 0) {
        if (-not (Test-DebugPort)) {
          Start-Sleep -Milliseconds 1300
          if (@(Get-Process ChatGPT -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }).Count -gt 0 -and
              -not (Test-DebugPort)) {
            Write-Log 'Normal Codex launch detected; relaunching with the local skin.'
            & $SkinScript apply -Port $Port -RestartCodex -NoWatcher *> $null
          }
        } elseif (-not (Test-InjectorAlive)) {
          Write-Log 'Skin runtime stopped; starting it again.'
          & $SkinScript apply -Port $Port -NoWatcher *> $null
        }
      }
    } catch {
      Write-Log "Watcher cycle failed: $($_.Exception.Message)"
    }
    Start-Sleep -Seconds ([Math]::Max(1, $PollSeconds))
  }
  Write-Log 'Watcher disabled.'
} finally {
  Remove-Item -LiteralPath $WatcherStatePath -Force -ErrorAction SilentlyContinue
  try { $mutex.ReleaseMutex() } catch {}
  $mutex.Dispose()
}
