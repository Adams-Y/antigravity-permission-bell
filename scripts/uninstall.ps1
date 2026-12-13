$ErrorActionPreference = 'Stop'
$pluginRoot = Split-Path -Parent $PSScriptRoot

# 1. Stop any active watcher processes spawned by this plugin
$stateRoot = Join-Path $pluginRoot 'state'
if (Test-Path -LiteralPath $stateRoot -PathType Container) {
    $lockFiles = Get-ChildItem -LiteralPath $stateRoot -Filter 'watcher.lock' -Recurse -File -ErrorAction SilentlyContinue
    foreach ($lf in $lockFiles) {
        try {
            $raw = [System.IO.File]::ReadAllText($lf.FullName, [System.Text.UTF8Encoding]::new($false))
            $lock = $raw | ConvertFrom-Json
            if ($null -eq $lock -or $null -eq $lock.pid -or $null -eq $lock.startTimeTicks) { continue }
            $proc = Get-Process -Id ([int]$lock.pid) -ErrorAction Stop
            if ($proc.ProcessName -like '*powershell*' -and $proc.StartTime.ToUniversalTime().Ticks -eq [long]$lock.startTimeTicks) {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                Write-Output "Stopped active watcher process (PID $($proc.Id))."
            }
        } catch {
            # Ignore stale or already-exited watcher locks
        }
    }
}

# 2. Unlock code files if NTFS ACL lock was applied
$lockScript = Join-Path $PSScriptRoot 'acl_lock.ps1'
if (Test-Path -LiteralPath $lockScript -PathType Leaf) {
    try { & $lockScript -Action Unlock } catch {}
}

# 3. Schedule removal of ONLY this plugin directory
Write-Output "To completely uninstall, close Antigravity and remove: $pluginRoot"
$tempBat = Join-Path $env:TEMP "remove_permission_bell_$PID.cmd"
$cmd = "@echo off`r`ntimeout /t 2 /nobreak >nul`r`nrmdir /s /q `"$pluginRoot`"`r`ndel `"%~f0`"`r`n"
[System.IO.File]::WriteAllText($tempBat, $cmd, [System.Text.Encoding]::Default)
Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $tempBat) -WindowStyle Hidden
Write-Output 'Scheduled self-cleanup of plugin directory in 2 seconds.'
