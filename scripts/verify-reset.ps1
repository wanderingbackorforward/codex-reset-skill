# Read-only verification that the OpenAI Codex reset is complete.
# Exit 0 = fully reset, exit 1 = reset incomplete (reasons printed).
$ErrorActionPreference = 'SilentlyContinue'
$failures = @()

$packages = @(Get-AppxPackage -Name OpenAI.Codex)
if ($packages.Count -ne 0) {
  $failures += "desktop package still installed ($($packages.Count) package(s), version $($packages[0].Version))"
}

$procs = @(Get-Process | Where-Object { $_.ProcessName -like 'codex*' })
if ($procs.Count -ne 0) {
  $failures += "$($procs.Count) codex process(es) still running"
}

$svc = Get-Service -Name 'CodexSandboxService.OpenAI.Codex'
if ($svc) {
  $failures += "sandbox service present (status $($svc.Status))"
}

if ([Environment]::GetEnvironmentVariable('CODEX_HOME', 'User')) {
  $failures += 'user-level CODEX_HOME still set'
}

$paths = @(
  "$env:USERPROFILE\.codex"
  [Environment]::GetEnvironmentVariable('CODEX_HOME', 'User')
  "$env:LOCALAPPDATA\OpenAI\Codex"
  "$env:USERPROFILE\.cache\codex-runtimes"
  "$env:APPDATA\npm\node_modules\@openai\codex"
)
$paths += @(Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\Packages" -Directory -Filter 'OpenAI.Codex_*' |
  ForEach-Object { $_.FullName })

$seen = @{}
foreach ($path in $paths) {
  if (-not $path -or $seen.ContainsKey($path)) { continue }
  $seen[$path] = $true
  if (Test-Path -LiteralPath $path) { $failures += "data directory still exists: $path" }
}

if ($failures.Count) {
  Write-Output 'RESET INCOMPLETE'
  foreach ($reason in $failures) { Write-Output " - $reason" }
  exit 1
}

Write-Output 'RESET VERIFIED: package, processes, service, CODEX_HOME and data directories all clear.'
exit 0
