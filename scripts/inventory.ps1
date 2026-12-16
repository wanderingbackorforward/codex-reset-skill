# Read-only inventory of OpenAI Codex installs, processes and data locations.
# Changes nothing; safe to run at any time.
$ErrorActionPreference = 'SilentlyContinue'

Write-Output '=== Desktop package ==='
Get-AppxPackage -Name OpenAI.Codex |
  Select-Object Name, Version, PackageFullName, InstallLocation |
  Format-List

Write-Output '=== Processes ==='
$procs = @(Get-Process | Where-Object { $_.ProcessName -like 'codex*' } |
  Select-Object ProcessName, Id, Path)
if ($procs.Count) { $procs | Format-List } else { Write-Output '(none)' }

Write-Output '=== Sandbox service ==='
$svc = Get-Service -Name 'CodexSandboxService.OpenAI.Codex'
if ($svc) { $svc | Select-Object Name, Status, StartType | Format-List } else { Write-Output '(absent)' }

Write-Output '=== CODEX_HOME (User) ==='
$codexHome = [Environment]::GetEnvironmentVariable('CODEX_HOME', 'User')
if ($codexHome) { Write-Output $codexHome } else { Write-Output '(not set; default home applies)' }

$paths = @(
  "$env:USERPROFILE\.codex"
  $codexHome
  "$env:LOCALAPPDATA\OpenAI\Codex"
  "$env:USERPROFILE\.cache\codex-runtimes"
  "$env:APPDATA\npm\node_modules\@openai\codex"
)
$paths += @(Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\Packages" -Directory -Filter 'OpenAI.Codex_*' |
  ForEach-Object { $_.FullName })

Write-Output '=== Data directories ==='
$seen = @{}
$rows = foreach ($path in $paths) {
  if (-not $path -or $seen.ContainsKey($path)) { continue }
  $seen[$path] = $true
  if (Test-Path -LiteralPath $path) {
    $m = Get-ChildItem -LiteralPath $path -Recurse -File -Force |
      Measure-Object -Property Length -Sum
    [PSCustomObject]@{ Path = $path; Exists = $true; Files = $m.Count; SizeMB = [math]::Round($m.Sum / 1MB, 2) }
  } else {
    [PSCustomObject]@{ Path = $path; Exists = $false; Files = 0; SizeMB = 0 }
  }
}
$rows | Format-Table -AutoSize
