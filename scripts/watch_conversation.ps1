param(
    [Parameter(Mandatory = $true)]
    [string]$ConvHash
)

$ErrorActionPreference = 'SilentlyContinue'
if ($ConvHash -notmatch '^[a-f0-9]{16,64}$') { exit 0 }

$pluginRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')

$cfg = Get-SafeConfig $pluginRoot
Test-ManifestHashes $pluginRoot | Out-Null

$convDir = Join-Path (Join-Path $pluginRoot 'state') $ConvHash
if (-not (Test-Path -LiteralPath $convDir)) { exit 0 }
$lockPath = Join-Path $convDir 'watcher.lock'

function Acquire-WatcherLock {
    if (Test-LockAlive $lockPath) { return $false }
    try {
        $proc = Get-Process -Id $PID -ErrorAction Stop
        $lockObj = @{
            pid = $PID
            startTimeTicks = $proc.StartTime.ToUniversalTime().Ticks
            acquiredAtUnixMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        } | ConvertTo-Json -Compress
        return (Write-AtomicText -TargetPath $lockPath -Content $lockObj)
    } catch {
        return $false
    }
}

function Test-HostRunning {
    try {
        $procs = Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like '*Antigravity*' }
        return ($null -ne $procs -and @($procs).Count -gt 0)
    } catch {
        return $true
    }
}

if (-not (Acquire-WatcherLock)) { exit 0 }

$firstRungCalls = @{}
$lastSoundUnixMs = 0
$repeatCount = 0

try {
    while ($true) {
        $nowMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $stateFiles = @()
        if (Test-Path -LiteralPath $convDir) {
            $stateFiles = @(Get-ChildItem -LiteralPath $convDir -Filter '*.json' -File | Where-Object { $_.Name -ne 'watcher.lock' })
        }

        if ($stateFiles.Count -eq 0) {
            # Release lock then double-check to close Pre-exit race window
            if (Test-Path -LiteralPath $lockPath) { Remove-Item -LiteralPath $lockPath -Force }
            Start-Sleep -Milliseconds 250
            $recheck = @()
            if (Test-Path -LiteralPath $convDir) {
                $recheck = @(Get-ChildItem -LiteralPath $convDir -Filter '*.json' -File | Where-Object { $_.Name -ne 'watcher.lock' })
            }
            if ($recheck.Count -gt 0) {
                if (-not (Acquire-WatcherLock)) { break }
                continue
            }
            if (Test-Path -LiteralPath $convDir) {
                $rem = @(Get-ChildItem -LiteralPath $convDir -Force)
                if ($rem.Count -eq 0) { Remove-Item -LiteralPath $convDir -Force }
            }
            break
        }

        if (-not (Test-HostRunning)) {
            break
        }

        $oldestAgeMs = 0
        $activeMeta = $null
        $needsFirstRing = $false
        $staleLimitMs = [long]$cfg.staleStateMaxAgeMinutes * 60000

        foreach ($sf in $stateFiles) {
            try {
                $raw = [System.IO.File]::ReadAllText($sf.FullName, [System.Text.UTF8Encoding]::new($false))
                $st = $raw | ConvertFrom-Json
                if ($null -eq $st -or $null -eq $st.createdAtUnixMs) { continue }
                $ageMs = $nowMs - [long]$st.createdAtUnixMs

                if ($ageMs -gt $staleLimitMs -and $st.maxRepeats -ge 0 -and $repeatCount -ge $st.maxRepeats) {
                    Remove-Item -LiteralPath $sf.FullName -Force
                    continue
                }

                if ($ageMs -gt $oldestAgeMs) {
                    $oldestAgeMs = $ageMs
                    $activeMeta = $st
                }

                if ($ageMs -ge [long]$st.delayMs -and -not $firstRungCalls.ContainsKey($st.key)) {
                    $needsFirstRing = $true
                    $firstRungCalls[$st.key] = $true
                    if ($null -eq $activeMeta) { $activeMeta = $st }
                }
            } catch {
                Remove-Item -LiteralPath $sf.FullName -Force
            }
        }

        if ($null -ne $activeMeta) {
            $mergeOk = ($lastSoundUnixMs -eq 0) -or (($nowMs - $lastSoundUnixMs) -ge $cfg.conversationMergeMs)
            if ($needsFirstRing -and $mergeOk) {
                $soundToPlay = if ($activeMeta.soundMode -eq 'two_tier') { $activeMeta.firstSoundPath } else { $activeMeta.repeatSoundPath }
                Invoke-SafeSoundPlay -PluginRoot $pluginRoot -RawPath $soundToPlay | Out-Null
                $lastSoundUnixMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                $repeatCount = 0
            } elseif ($lastSoundUnixMs -gt 0) {
                $maxRep = [int]$activeMeta.maxRepeats
                $repInterval = [long]$activeMeta.repeatIntervalMs
                if (($maxRep -lt 0 -or $repeatCount -lt $maxRep) -and (($nowMs - $lastSoundUnixMs) -ge $repInterval)) {
                    Invoke-SafeSoundPlay -PluginRoot $pluginRoot -RawPath $activeMeta.repeatSoundPath | Out-Null
                    $lastSoundUnixMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                    $repeatCount++
                }
            }
        }

        $sleepMs = if ($lastSoundUnixMs -eq 0) { 1000 } else { 5000 }
        Start-Sleep -Milliseconds $sleepMs
    }
} finally {
    if (Test-Path -LiteralPath $lockPath) {
        Remove-Item -LiteralPath $lockPath -Force
    }
}
exit 0
