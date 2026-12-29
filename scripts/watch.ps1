[CmdletBinding()]
param(
  [int]$Port = 9335,
  [int]$PollSeconds = 3
)

$ErrorActionPreference = 'Stop'
$SkinScript = Join-Path $PSScriptRoot 'skin.ps1'
. $SkinScript -Port $Port
$LogPath = Join-Path $RuntimeRoot 'watcher.log'
New-Item -ItemType Directory -Force -Path $RuntimeRoot | Out-Null

$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\CodexOneClickSkinWatcher', [ref]$createdNew)
if (-not $createdNew) { $mutex.Dispose(); exit 0 }

function Write-Log([string]$Message) {
  $line = "[$((Get-Date).ToString('s'))] $Message`r`n"
  [System.IO.File]::AppendAllText($LogPath, $line, (New-Object System.Text.UTF8Encoding($false)))
}

try {
  @{ watcherPid = $PID; watcherPath = $PSCommandPath; port = $Port; startedAt = (Get-Date).ToString('o') } |
    ConvertTo-Json | Set-Content -LiteralPath $WatcherStatePath -Encoding UTF8
  Write-Log "Watcher started on port $Port."

  while (-not (Test-Path -LiteralPath $DisabledPath)) {
    try {
      $windows = @(Get-RunningCodex | Where-Object { $_.MainWindowHandle -ne 0 })
      if ($windows.Count -gt 0) {
        if (-not (Test-CodexDebugPort)) {
          Start-Sleep -Milliseconds 1300
          if (-not (Test-Path -LiteralPath $DisabledPath) -and
              @(Get-RunningCodex | Where-Object { $_.MainWindowHandle -ne 0 }).Count -gt 0 -and
              -not (Test-CodexDebugPort)) {
            Write-Log 'Normal Codex launch detected; relaunching with the local skin.'
            & $SkinScript apply -Port $Port -RestartCodex -NoWatcher *> $null
          }
        } elseif (-not (Get-SkinWorker injector) -and -not (Test-Path -LiteralPath $DisabledPath)) {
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
