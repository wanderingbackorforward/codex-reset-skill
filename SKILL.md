---
name: codex-reset-skill
description: Completely reset the OpenAI Codex desktop app and CLI environment on Windows, covering inventory, backup, uninstall, data cleanup and fresh-install verification. Use when the user asks to clean Codex records, wipe Codex configuration or sessions, remove leftover Codex data, or fix recurring Codex problems by reinstalling. Do not use for ordinary Codex troubleshooting.
---

# Codex Reset

Perform a full reset of the OpenAI Codex environment on Windows. Work through the phases in order; never skip the backup or the verification.

Reference run (2026-12, Windows 11, Codex 26.1212.2500.0): five data locations totalled about 4.75 GB in roughly 15,000 files — 1.4 GB session store, 1.2 GB local runtimes, 1.6 GB MSIX package data, 515 MB npm CLI, plus caches. Use these figures to sanity-check the inventory, not as fixed expectations.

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

Before stopping anything, confirm the backup target exists and has at least the inventoried size free. Prefer a non-system drive and a path outside any git repository; write the backup path down where the user can find it later.

## Phase 2 — Stop everything

Stop the sandbox service first, then the processes. Killing `codex.exe` first does not work in isolation: children respawn within seconds (observed: `codex.exe` and `codex-computer-use-swift` both came back) until the service is down.

1. Stop the service. It runs elevated, so a plain `Stop-Service` fails with access denied:
   ```powershell
   Start-Process sc.exe -Verb RunAs -ArgumentList 'stop','CodexSandboxService.OpenAI.Codex' -Wait -PassThru
   ```
   A UAC dialog appears; the user must approve it. Elevate through a direct executable (`sc.exe`) rather than `powershell -EncodedCommand` — the PowerShell route occasionally fails to launch (process exit code -1, no side effects). If the call returns -1, treat elevation as not started and retry. Windows 11 also ships `sudo.exe`, which can be used instead.
2. Kill remaining `codex*` processes.
3. Re-check: zero `codex*` processes and the service `Stopped` (or absent). Killing processes can respawn children, so verify after the service is down.

## Phase 3 — Backup before deleting

Copy every existing data directory:

```powershell
robocopy <src> <dst> /E /COPY:DAT /DCOPY:DAT /R:2 /W:1 /XJ /NFL /NDL /NP
```

- Robocopy exit codes 0–7 mean success; 8+ means at least some files failed. Exit 9 (failures plus files copied) is acceptable only when the failures are exactly the locked MSIX registry logs listed below; anything else is a real backup gap.
- Verify by comparing file count and total bytes between source and backup, and diff the relative path lists to name any missing file. Delete nothing until the comparison is clean or the only gaps are the six known logs.
- Locked MSIX files (`SystemAppData\Helium\User.dat`, `UserClasses.dat` and their `.LOG1`/`.LOG2` companions) cannot be copied even elevated. Six such registry log files hold no session data — record them and continue.
- Backups contain `auth.json` (login credentials). Treat the backup as secret; never upload it or put it in a public repo, and do not leave it inside a git working tree.

## Phase 4 — Remove the environment

1. Uninstall the desktop app: `Get-AppxPackage -Name OpenAI.Codex | Remove-AppxPackage`.
2. Delete the user-level variable: `[Environment]::SetEnvironmentVariable('CODEX_HOME', $null, 'User')`.
3. Delete every data directory found in Phase 1. The MSIX package directory under `%LOCALAPPDATA%\Packages` is normally removed by the uninstall; if it survives, delete it.
4. Remove the leftover service registration. Uninstalling leaves `CodexSandboxService.OpenAI.Codex` registered as a stopped `WIN32_PACKAGED_PROCESS`, which Phase 5 flags as incomplete. Delete it elevated:
   ```powershell
   Start-Process sc.exe -Verb RunAs -ArgumentList 'delete','CodexSandboxService.OpenAI.Codex' -Wait -PassThru
   ```
5. Clean the npm CLI leftovers. Deleting `%APPDATA%\npm\node_modules\@openai\codex` leaves `codex`, `codex.cmd` and `codex.ps1` shims in `%APPDATA%\npm` pointing at a removed module. Run `npm uninstall -g @openai/codex` instead of deleting, or remove those shims explicitly.
6. If deletion moved items to the Recycle Bin rather than purging them, say so — the disk space is not freed until the bin is emptied, and the old data still exists there.

## Phase 5 — Verify the reset

Run `scripts/verify-reset.ps1`. It passes only when all of these hold:

- desktop package count 0
- no `codex*` processes
- sandbox service absent (a remaining registration fails this check — go back to Phase 4 step 4)
- user `CODEX_HOME` unset
- every data directory absent

Report the script output verbatim. A partial pass is a fail; fix the remainder and re-run.

## Phase 6 — Fresh install and acceptance

Use an official source only. On Windows the Codex app is the Microsoft Store listing whose page title is **ChatGPT** (product ID `9PLM9XGG6VKS`) — identify it by package family, not by title. Store search returns lookalike apps named "Codex"; the listing is correct only when its package family is `OpenAI.Codex_2p2nqsd0c76g0` and the publisher is OpenAI. Confirm with:

```powershell
winget search --source msstore OpenAI
```

which prints the matching PackageFamilyName, then install:

```powershell
winget install --id 9PLM9XGG6VKS --source msstore --accept-package-agreements --accept-source-agreements
```

The download is large (the MSIX is about 776 MB); allow minutes. Offline alternative: the official CDN MSIX `https://persistent.oaistatic.com/codex-app-prod/ChatGPT-x64.msix` (same package family; verify the signature comes from OpenAI before installing).

Then verify:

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
