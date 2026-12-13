$ErrorActionPreference = 'SilentlyContinue'

function Get-ShortSha256 {
    param(
        [string]$Text,
        [int]$Length = 32
    )
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $hash = $sha.ComputeHash($bytes)
        $hex = ([System.BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
        if ($Length -gt 0 -and $Length -lt $hex.Length) {
            return $hex.Substring(0, $Length)
        }
        return $hex
    } finally {
        $sha.Dispose()
    }
}

function Test-SafeId {
    param([string]$Value)
    if ([string]::IsNullOrEmpty($Value)) { return $false }
    return ($Value -match '^[a-zA-Z0-9_-]{1,128}$')
}

function Ensure-Directory {
    param([string]$DirPath)
    if (-not (Test-Path -LiteralPath $DirPath)) {
        [System.IO.Directory]::CreateDirectory($DirPath) | Out-Null
    }
}

function Write-HealthCode {
    param(
        [string]$PluginRoot,
        [string]$Code
    )
    try {
        $logsDir = Join-Path $PluginRoot 'logs'
        Ensure-Directory $logsDir
        $healthPath = Join-Path $logsDir 'health.txt'
        if (Test-Path -LiteralPath $healthPath) {
            $len = (Get-Item -LiteralPath $healthPath).Length
            if ($len -ge 262144) {
                $bak2 = "$healthPath.2"
                $bak1 = "$healthPath.1"
                if (Test-Path -LiteralPath $bak2) { Remove-Item -LiteralPath $bak2 -Force }
                if (Test-Path -LiteralPath $bak1) { Move-Item -LiteralPath $bak1 -Destination $bak2 -Force }
                Move-Item -LiteralPath $healthPath -Destination $bak1 -Force
            }
        }
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $safeCode = ($Code -replace '[^a-zA-Z0-9_:-]', '_')
        [System.IO.File]::AppendAllText($healthPath, "[$ts] $safeCode`r`n", [System.Text.UTF8Encoding]::new($false))
    } catch {
        # Never block caller
    }
}

function Write-DebugMeta {
    param(
        [string]$PluginRoot,
        [hashtable]$Config,
        [string]$Message
    )
    if (-not $Config -or -not $Config.debugMetadataLog) { return }
    try {
        $logsDir = Join-Path $PluginRoot 'logs'
        Ensure-Directory $logsDir
        $dbgPath = Join-Path $logsDir 'debug_meta.log'
        if (Test-Path -LiteralPath $dbgPath) {
            $len = (Get-Item -LiteralPath $dbgPath).Length
            if ($len -ge 1048576) {
                $bak2 = "$dbgPath.2"
                $bak1 = "$dbgPath.1"
                if (Test-Path -LiteralPath $bak2) { Remove-Item -LiteralPath $bak2 -Force }
                if (Test-Path -LiteralPath $bak1) { Move-Item -LiteralPath $bak1 -Destination $bak2 -Force }
                Move-Item -LiteralPath $dbgPath -Destination $bak1 -Force
            }
        }
        $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
        [System.IO.File]::AppendAllText($dbgPath, "[$ts] $Message`r`n", [System.Text.UTF8Encoding]::new($false))
    } catch {}
}

function Clamp-Int {
    param([object]$Val, [int]$Min, [int]$Max, [int]$Default)
    try {
        if ($null -eq $Val) { return $Default }
        $n = [int]$Val
        if ($n -lt $Min) { return $Min }
        if ($n -gt $Max) { return $Max }
        return $n
    } catch {
        return $Default
    }
}

function Get-DefaultConfig {
    return @{
        enabled = $true
        defaultProfile = 'balanced'
        profiles = @{
            strict = @{
                delayMs = 1500
                repeatIntervalMs = 60000
                maxRepeats = 5
                soundMode = 'single'
                firstSoundPath = 'Windows Exclamation.wav'
                repeatSoundPath = 'Windows Exclamation.wav'
            }
            balanced = @{
                delayMs = 2000
                repeatIntervalMs = 60000
                maxRepeats = 5
                soundMode = 'two_tier'
                firstSoundPath = 'Windows Notify.wav'
                repeatSoundPath = 'Windows Exclamation.wav'
            }
            relaxed = @{
                delayMs = 4500
                repeatIntervalMs = 60000
                maxRepeats = 5
                soundMode = 'single'
                firstSoundPath = 'Windows Exclamation.wav'
                repeatSoundPath = 'Windows Exclamation.wav'
            }
        }
        workspaceProfiles = @{}
        maxConcurrentWatchers = 16
        conversationMergeMs = 2500
        staleStateMaxAgeMinutes = 15
        watchedTools = @('run_command', 'write_file', 'edit_file', 'read_file')
        stopSoundEnabled = $false
        stopSoundPath = 'Windows Notify.wav'
        debugMetadataLog = $false
    }
}

function Get-SafeConfig {
    param([string]$PluginRoot)
    $defaults = Get-DefaultConfig
    $cfgPath = Join-Path $PluginRoot 'config.json'
    if (-not (Test-Path -LiteralPath $cfgPath)) {
        Write-HealthCode $PluginRoot 'config_missing_fallback'
        return $defaults
    }
    try {
        $raw = [System.IO.File]::ReadAllText($cfgPath, [System.Text.UTF8Encoding]::new($false))
        $obj = $raw | ConvertFrom-Json
        if ($null -eq $obj) { throw 'null config' }

        $cfg = Get-DefaultConfig
        if ($null -ne $obj.enabled) { $cfg.enabled = [bool]$obj.enabled }
        if ($obj.defaultProfile -and $cfg.profiles.ContainsKey([string]$obj.defaultProfile)) {
            $cfg.defaultProfile = [string]$obj.defaultProfile
        }
        $cfg.maxConcurrentWatchers = Clamp-Int $obj.maxConcurrentWatchers 1 64 16
        $cfg.conversationMergeMs = Clamp-Int $obj.conversationMergeMs 0 30000 2500
        $cfg.staleStateMaxAgeMinutes = Clamp-Int $obj.staleStateMaxAgeMinutes 5 240 15
        if ($null -ne $obj.stopSoundEnabled) { $cfg.stopSoundEnabled = [bool]$obj.stopSoundEnabled }
        if ($obj.stopSoundPath) { $cfg.stopSoundPath = [string]$obj.stopSoundPath }
        if ($null -ne $obj.debugMetadataLog) { $cfg.debugMetadataLog = [bool]$obj.debugMetadataLog }

        if ($obj.watchedTools) {
            $list = @()
            foreach ($t in $obj.watchedTools) {
                $ts = [string]$t
                if (Test-SafeId $ts) { $list += $ts }
            }
            if ($list.Count -gt 0) { $cfg.watchedTools = $list }
        }

        if ($obj.profiles) {
            foreach ($prop in $obj.profiles.PSObject.Properties) {
                $pName = [string]$prop.Name
                $pVal = $prop.Value
                if (-not (Test-SafeId $pName) -or $null -eq $pVal) { continue }
                $mode = if ($pVal.soundMode -eq 'two_tier') { 'two_tier' } else { 'single' }
                $cfg.profiles[$pName] = @{
                    delayMs = Clamp-Int $pVal.delayMs 500 60000 2000
                    repeatIntervalMs = Clamp-Int $pVal.repeatIntervalMs 10000 3600000 60000
                    maxRepeats = Clamp-Int $pVal.maxRepeats -1 100 5
                    soundMode = $mode
                    firstSoundPath = if ($pVal.firstSoundPath) { [string]$pVal.firstSoundPath } else { 'Windows Exclamation.wav' }
                    repeatSoundPath = if ($pVal.repeatSoundPath) { [string]$pVal.repeatSoundPath } else { 'Windows Exclamation.wav' }
                }
            }
        }

        if ($obj.workspaceProfiles) {
            foreach ($wp in $obj.workspaceProfiles.PSObject.Properties) {
                $k = [string]$wp.Name
                $v = [string]$wp.Value
                if (-not [string]::IsNullOrWhiteSpace($k) -and $cfg.profiles.ContainsKey($v)) {
                    $cfg.workspaceProfiles[$k] = $v
                }
            }
        }
        return $cfg
    } catch {
        Write-HealthCode $PluginRoot 'config_invalid_fallback'
        return $defaults
    }
}

function Normalize-WinPath {
    param([string]$PathStr)
    if ([string]::IsNullOrWhiteSpace($PathStr)) { return '' }
    try {
        $full = [System.IO.Path]::GetFullPath($PathStr.Trim())
        return $full.TrimEnd('\', '/')
    } catch {
        return ''
    }
}

function Resolve-Profile {
    param(
        [hashtable]$Config,
        [string]$Cwd,
        [object[]]$WorkspacePaths
    )
    $selectedName = $Config.defaultProfile
    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($Cwd)) { $candidates += $Cwd }
    if ($null -ne $WorkspacePaths) {
        foreach ($w in $WorkspacePaths) {
            if (-not [string]::IsNullOrWhiteSpace([string]$w)) { $candidates += [string]$w }
        }
    }

    $bestLen = -1
    foreach ($cand in $candidates) {
        $normCand = Normalize-WinPath $cand
        if ([string]::IsNullOrEmpty($normCand)) { continue }
        foreach ($entry in $Config.workspaceProfiles.GetEnumerator()) {
            $normPrefix = Normalize-WinPath $entry.Key
            if ([string]::IsNullOrEmpty($normPrefix)) { continue }
            $isMatch = ($normCand -ieq $normPrefix) -or ($normCand.StartsWith($normPrefix + '\', [System.StringComparison]::OrdinalIgnoreCase))
            if ($isMatch -and $normPrefix.Length -gt $bestLen) {
                $bestLen = $normPrefix.Length
                $selectedName = $entry.Value
            }
        }
    }

    if ($Config.profiles.ContainsKey($selectedName)) {
        return $Config.profiles[$selectedName]
    }
    return $Config.profiles[$Config.defaultProfile]
}

function Test-NoReparsePoint {
    param([string]$FilePath, [string]$AllowedRoot)
    try {
        $curr = Get-Item -LiteralPath $FilePath -Force
        if ($curr.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return $false }
        $parent = Split-Path -Parent $FilePath
        while (-not [string]::IsNullOrEmpty($parent) -and $parent.Length -ge $AllowedRoot.Length) {
            $pItem = Get-Item -LiteralPath $parent -Force
            if ($pItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return $false }
            if ($parent -ieq $AllowedRoot) { break }
            $parent = Split-Path -Parent $parent
        }
        return $true
    } catch {
        return $false
    }
}

function Resolve-SafeWavPath {
    param(
        [string]$PluginRoot,
        [string]$RawPath
    )
    if ([string]::IsNullOrWhiteSpace($RawPath)) { return $null }
    $trimmed = $RawPath.Trim()
    if ($trimmed -match '^(\\\\|//|http:|https:|file:|\\\\\?\\)') { return $null }

    $sysMedia = Normalize-WinPath (Join-Path $env:SystemRoot 'Media')
    $pluginSounds = Normalize-WinPath (Join-Path $PluginRoot 'sounds')

    $candidate = $trimmed
    if (-not [System.IO.Path]::IsPathRooted($candidate)) {
        $inSounds = Join-Path $pluginSounds $candidate
        if (Test-Path -LiteralPath $inSounds) {
            $candidate = $inSounds
        } else {
            $candidate = Join-Path $sysMedia $candidate
        }
    }

    $full = Normalize-WinPath $candidate
    if ([string]::IsNullOrEmpty($full)) { return $null }
    if ($full -notmatch '^[a-zA-Z]:\\') { return $null }
    if (-not $full.EndsWith('.wav', [System.StringComparison]::OrdinalIgnoreCase)) { return $null }

    $matchedRoot = $null
    if ($full.StartsWith($sysMedia + '\', [System.StringComparison]::OrdinalIgnoreCase)) { $matchedRoot = $sysMedia }
    elseif ($full.StartsWith($pluginSounds + '\', [System.StringComparison]::OrdinalIgnoreCase)) { $matchedRoot = $pluginSounds }
    if ($null -eq $matchedRoot) { return $null }

    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return $null }
    if (-not (Test-NoReparsePoint -FilePath $full -AllowedRoot $matchedRoot)) { return $null }

    # Verify RIFF + WAVE header
    try {
        $fs = [System.IO.File]::OpenRead($full)
        try {
            $hdr = New-Object byte[] 12
            $read = $fs.Read($hdr, 0, 12)
            if ($read -lt 12) { return $null }
            $riff = [System.Text.Encoding]::ASCII.GetString($hdr, 0, 4)
            $wave = [System.Text.Encoding]::ASCII.GetString($hdr, 8, 4)
            if ($riff -ne 'RIFF' -or $wave -ne 'WAVE') { return $null }
        } finally {
            $fs.Dispose()
        }
    } catch {
        return $null
    }

    return $full
}

function Invoke-SafeSoundPlay {
    param(
        [string]$PluginRoot,
        [string]$RawPath
    )
    $safePath = Resolve-SafeWavPath -PluginRoot $PluginRoot -RawPath $RawPath
    if ($null -ne $safePath) {
        try {
            $player = New-Object System.Media.SoundPlayer $safePath
            try {
                $player.PlaySync()
                return $true
            } finally {
                $player.Dispose()
            }
        } catch {
            Write-HealthCode $PluginRoot 'audio_play_fail'
        }
    } else {
        Write-HealthCode $PluginRoot 'audio_path_invalid_fallback'
    }

    try {
        [System.Media.SystemSounds]::Exclamation.Play()
        Start-Sleep -Milliseconds 500
    } catch {
        Write-HealthCode $PluginRoot 'audio_sys_fallback_fail'
    }
    return $false
}

function Write-AtomicText {
    param(
        [string]$TargetPath,
        [string]$Content,
        [switch]$NoOverwrite
    )
    $dir = Split-Path -Parent $TargetPath
    Ensure-Directory $dir
    if ($NoOverwrite -and (Test-Path -LiteralPath $TargetPath)) { return $false }

    $tmpPath = "$TargetPath.tmp.$PID.$([Guid]::NewGuid().ToString('N').Substring(0,8))"
    try {
        [System.IO.File]::WriteAllText($tmpPath, $Content, [System.Text.UTF8Encoding]::new($false))
        if ($NoOverwrite) {
            if (Test-Path -LiteralPath $TargetPath) {
                Remove-Item -LiteralPath $tmpPath -Force
                return $false
            }
            [System.IO.File]::Move($tmpPath, $TargetPath)
        } else {
            if (Test-Path -LiteralPath $TargetPath) {
                [System.IO.File]::Replace($tmpPath, $TargetPath, $null)
            } else {
                [System.IO.File]::Move($tmpPath, $TargetPath)
            }
        }
        return $true
    } catch {
        if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force }
        return $false
    }
}

function Test-LockAlive {
    param([string]$LockPath)
    if (-not (Test-Path -LiteralPath $LockPath)) { return $false }
    try {
        $raw = [System.IO.File]::ReadAllText($LockPath, [System.Text.UTF8Encoding]::new($false))
        $lock = $raw | ConvertFrom-Json
        if ($null -eq $lock -or $null -eq $lock.pid -or $null -eq $lock.startTimeTicks) { return $false }
        $proc = Get-Process -Id ([int]$lock.pid) -ErrorAction Stop
        $ticks = $proc.StartTime.ToUniversalTime().Ticks
        return ($ticks -eq [long]$lock.startTimeTicks)
    } catch {
        return $false
    }
}

function Test-ManifestHashes {
    param([string]$PluginRoot)
    $manifestPath = Join-Path (Join-Path $PluginRoot 'manifest') 'manifest.sha256'
    if (-not (Test-Path -LiteralPath $manifestPath)) { return $true }
    try {
        $lines = Get-Content -LiteralPath $manifestPath -ErrorAction Stop
        foreach ($line in $lines) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $parts = $line -split '\s{2,}', 2
            if ($parts.Count -ne 2) { continue }
            $expected = $parts[0].Trim().ToLowerInvariant()
            $rel = $parts[1].Trim()
            $target = Join-Path $PluginRoot $rel
            if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
                Write-HealthCode $PluginRoot 'hash_missing_file'
                return $false
            }
            $actual = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actual -ne $expected) {
                Write-HealthCode $PluginRoot 'hash_mismatch'
                return $false
            }
        }
        return $true
    } catch {
        Write-HealthCode $PluginRoot 'hash_check_error'
        return $false
    }
}
