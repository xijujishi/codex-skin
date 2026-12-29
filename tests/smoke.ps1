[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$failures = New-Object System.Collections.Generic.List[string]

function Assert([bool]$Condition, [string]$Message) {
  if (-not $Condition) { $failures.Add($Message) }
}

$required = @(
  'README.md',
  'LICENSE',
  'SKILL.md',
  'apply-skin.cmd',
  'restore-skin.cmd',
  'assets\skin.css',
  'assets\composer.js',
  'assets\renderer-inject.js',
  'examples\composer.html',
  'examples\composer.gif',
  'tests\upgrade.ps1',
  'tests\composer.mjs',
  'scripts\injector.mjs',
  'scripts\skin.ps1',
  'scripts\watch.ps1'
)
foreach ($relative in $required) {
  Assert (Test-Path -LiteralPath (Join-Path $Root $relative)) "Missing required file: $relative"
}

foreach ($relative in @('scripts\skin.ps1', 'scripts\watch.ps1')) {
  $errors = $null
  $tokens = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile(
    (Join-Path $Root $relative), [ref]$tokens, [ref]$errors)
  Assert ($errors.Count -eq 0) "PowerShell parse error in $relative"
}

$skillText = Get-Content -LiteralPath (Join-Path $Root 'SKILL.md') -Raw -Encoding UTF8
Assert ($skillText -match '(?s)^---\s*\nname:\s*codex-one-click-skin\s*\ndescription:.+?\n---') 'SKILL.md frontmatter is invalid.'

$workflowText = Get-Content -LiteralPath (Join-Path $Root '.github\workflows\smoke.yml') -Raw -Encoding UTF8
Assert ($workflowText -match '(?m)^name:\s*Smoke tests\r?$') 'GitHub Actions workflow name is missing.'
Assert ($workflowText -match '(?m)^\s+runs-on:\s*windows-latest\r?$') 'GitHub Actions workflow must run on Windows.'

$node = (Get-Command node -ErrorAction SilentlyContinue).Source
if ($node) {
  & $node --check (Join-Path $Root 'scripts\injector.mjs')
  Assert ($LASTEXITCODE -eq 0) 'Node syntax check failed: scripts/injector.mjs'
  & $node --check (Join-Path $Root 'assets\renderer-inject.js')
  Assert ($LASTEXITCODE -eq 0) 'Node syntax check failed: assets/renderer-inject.js'
  & $node --check (Join-Path $Root 'assets\composer.js')
  Assert ($LASTEXITCODE -eq 0) 'Node syntax check failed: assets/composer.js'
  & $node (Join-Path $PSScriptRoot 'composer.mjs')
  Assert ($LASTEXITCODE -eq 0) 'Composer tests failed.'
}

$scriptText = Get-ChildItem -LiteralPath (Join-Path $Root 'scripts') -Recurse -File |
  Where-Object { $_.Extension -in '.ps1', '.mjs', '.js', '.vbs' } |
  ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }
$scriptJoined = $scriptText -join "`n"
$cssText = Get-Content -LiteralPath (Join-Path $Root 'assets\skin.css') -Raw -Encoding UTF8
Assert (-not ($scriptJoined -match '(?i)WindowsApps.*(Copy-Item|Move-Item|Set-Acl|takeown)')) 'Unsafe WindowsApps mutation found.'
Assert ($scriptJoined -match '127\.0\.0\.1') 'Loopback-only CDP endpoint is missing.'
Assert ($cssText -match 'pointer-events:\s*none') 'Decorative pointer-event guard is missing.'

$testRuntime = Join-Path ([System.IO.Path]::GetTempPath()) ("codex-skin-test-{0}" -f [guid]::NewGuid().ToString('N'))
try {
  $status = & (Join-Path $Root 'scripts\skin.ps1') status -Port 49335 -RuntimeRootOverride $testRuntime | ConvertFrom-Json
  Assert ($status.ok -eq $true) 'Status command did not return ok=true.'
  Assert ($status.installed -eq $false) 'Fresh test runtime should not be installed.'
  Assert ($status.verified -eq $false) 'Fresh test runtime should not be verified.'
} finally {
  if (Test-Path -LiteralPath $testRuntime) {
    Remove-Item -LiteralPath $testRuntime -Recurse -Force
  }
}

& (Join-Path $PSScriptRoot 'upgrade.ps1')

if ($failures.Count -gt 0) {
  $failures | ForEach-Object { Write-Error $_ }
  exit 1
}

Write-Host 'Smoke tests passed.'
