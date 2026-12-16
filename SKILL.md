---
name: codex-reset-skill
description: Completely reset the OpenAI Codex desktop app and CLI environment on Windows, covering inventory, backup, uninstall, data cleanup and fresh-install verification. Use when the user asks to clean Codex records, wipe Codex configuration or sessions, remove leftover Codex data, or fix recurring Codex problems by reinstalling. Do not use for ordinary Codex troubleshooting.
---

# Codex Reset

Perform a full reset of the OpenAI Codex environment on Windows. Work through the phases in order; never skip the backup or the verification.

## Phase 1 — Inventory

Run `scripts/inventory.ps1` and keep its output. It reports, without changing anything:

- installed desktop package (`Get-AppxPackage -Name OpenAI.Codex`)
- running `codex*` processes and the `CodexSandboxService.OpenAI.Codex` service
- the user-level `CODEX_HOME` value
- existence and size of every known data directory

Known data locations:

| Path | Holds |
|------|-------|
| `%USERPROFILE%\.codex` | default home: config, auth, sessions, sqlite state |
| value of user `CODEX_HOME` | custom home — the real data lives here when set |
| `%LOCALAPPDATA%\OpenAI\Codex` | desktop runtimes and helper binaries |
| `%LOCALAPPDATA%\Packages\OpenAI.Codex_*` | MSIX package data and embedded browser cache |
| `%USERPROFILE%\.cache\codex-runtimes` | downloaded runtimes |
| `%APPDATA%\npm\node_modules\@openai\codex` | npm CLI install |

Always read `CODEX_HOME` first. When it points elsewhere, a nearly empty `~/.codex` is a decoy and proves nothing.

## Phase 2 — Stop everything

1. Stop all `codex*` processes.
2. The sandbox service runs elevated; a plain `Stop-Service` fails with access denied. Escalate once:
   ```powershell
   $script = "Stop-Service -Name 'CodexSandboxService.OpenAI.Codex' -Force"
   $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
   Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile','-EncodedCommand',$enc -Wait
   ```
3. Re-check: zero `codex*` processes, service stopped or absent. Killing main processes can respawn children, so verify after the service is down.

## Phase 3 — Backup before deleting

Copy every existing data directory:

```powershell
robocopy <src> <dst> /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NP
```

- Robocopy exit codes 0–7 mean success; 8+ means failure.
- Verify by comparing file count and total bytes between source and backup. Delete nothing until they match.
- Locked MSIX files (`SystemAppData\Helium\*`, `Settings\*.LOG*`) may be uncopyable even elevated. Six such registry log files are not worth blocking on — record them and continue; they hold no session data.
- Backups contain `auth.json` (login credentials). Treat the backup as secret; never upload it or put it in a public repo.

## Phase 4 — Remove the environment

1. Uninstall the desktop app: `Get-AppxPackage -Name OpenAI.Codex | Remove-AppxPackage`.
2. Delete the user-level variable: `[Environment]::SetEnvironmentVariable('CODEX_HOME', $null, 'User')`.
3. Delete every data directory found in Phase 1.
4. If deletion moved items to the Recycle Bin rather than purging them, say so — the disk space is not freed until the bin is emptied, and the old data still exists there.

## Phase 5 — Verify the reset

Run `scripts/verify-reset.ps1`. It passes only when all of these hold:

- desktop package count 0
- no `codex*` processes
- sandbox service absent
- user `CODEX_HOME` unset
- every data directory absent

Report the script output verbatim. A partial pass is a fail; fix the remainder and re-run.

## Phase 6 — Fresh install and acceptance

The user installs the new version (official Microsoft Store or OpenAI source only — Store search returns lookalike apps with similar names). Then verify:

1. New version, service and processes healthy.
2. A fresh default home exists and `config.toml` points at the current install and the default home — no old paths, no old model or project entries.
3. Old session directories absent; `auth.json` freshly regenerated (means login succeeded).
4. Run one read-only task with the newly installed engine:
   ```powershell
   & <install>\app\resources\codex.exe exec --sandbox read-only --skip-git-repo-check --ephemeral --color never -C $env:TEMP 'Reply with exactly: OK. Do not call tools.'
   ```
5. Acceptance = correct reply. Log lines like `failed to refresh available models ... request timed out` followed by a successful reply are network retries, not a local-data failure — record them as a network follow-up instead of resetting again.

## Guard rails

- Never restore the backup wholesale. Restoring `auth.json`, sqlite state or caches reintroduces the original problem.
- Do not touch project code; only the paths listed in Phase 1.
- Keep the backup until the fresh install passes acceptance, then offer to remove it and empty the Recycle Bin.
- If problems persist after a clean pass, stop resetting and diagnose instead: model refresh timeouts point at network or proxy, repeated logins at account state, UI faults at the app itself.
