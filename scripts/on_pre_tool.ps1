$ErrorActionPreference = 'SilentlyContinue'
$pluginRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')

try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    $rawInput = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($rawInput)) { return }

    $data = $rawInput | ConvertFrom-Json
    if ($null -eq $data) { return }

    $cfg = Get-SafeConfig $pluginRoot
    if (-not $cfg.enabled) { return }

    $convId = [string]$data.conversationId
    $callId = if ($data.toolCall) { [string]$data.toolCall.id } else { '' }
    $toolName = if ($data.toolCall) { [string]$data.toolCall.name } else { '' }

    if (-not (Test-SafeId $convId) -or -not (Test-SafeId $callId) -or -not (Test-SafeId $toolName)) {
        return
    }
    if ($cfg.watchedTools -notcontains $toolName) {
        return
    }

    $convHash = Get-ShortSha256 $convId 32
    $callHash = Get-ShortSha256 $callId 32
    if ([string]::IsNullOrEmpty($convHash) -or [string]::IsNullOrEmpty($callHash)) { return }

    $profile = Resolve-Profile -Config $cfg -Cwd ([string]$data.cwd) -WorkspacePaths $data.workspacePaths

    $convDir = Join-Path (Join-Path $pluginRoot 'state') $convHash
    Ensure-Directory $convDir

    $stateObj = @{
        key = $callHash
        tool = $toolName
        createdAtUnixMs = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        delayMs = $profile.delayMs
        repeatIntervalMs = $profile.repeatIntervalMs
        maxRepeats = $profile.maxRepeats
        soundMode = $profile.soundMode
        firstSoundPath = $profile.firstSoundPath
        repeatSoundPath = $profile.repeatSoundPath
    } | ConvertTo-Json -Compress

    $stateFile = Join-Path $convDir "$callHash.json"
    Write-AtomicText -TargetPath $stateFile -Content $stateObj -NoOverwrite | Out-Null
    Write-DebugMeta $pluginRoot $cfg "pre conv=$($convHash.Substring(0,8)) call=$($callHash.Substring(0,8)) tool=$toolName"

    $lockPath = Join-Path $convDir 'watcher.lock'
    if (Test-LockAlive $lockPath) {
        return
    }

    # Count active conversation watchers
    $stateRoot = Join-Path $pluginRoot 'state'
    $activeCount = 0
    if (Test-Path -LiteralPath $stateRoot) {
        foreach ($d in (Get-ChildItem -LiteralPath $stateRoot -Directory)) {
            $lp = Join-Path $d.FullName 'watcher.lock'
            if (Test-LockAlive $lp) { $activeCount++ }
        }
    }

    if ($activeCount -ge $cfg.maxConcurrentWatchers) {
        Write-HealthCode $pluginRoot 'watcher_limit_fallback'
        $soundScript = Join-Path $PSScriptRoot 'test_sound.ps1'
        Start-Process -FilePath 'powershell.exe' `
            -ArgumentList @('-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $soundScript, '-QuickBeep', '-SoundPath', $profile.firstSoundPath) `
            -WorkingDirectory $PSScriptRoot `
            -WindowStyle Hidden | Out-Null
        return
    }

    $watchScript = Join-Path $PSScriptRoot 'watch_conversation.ps1'
    Start-Process -FilePath 'powershell.exe' `
        -ArgumentList @('-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $watchScript, '-ConvHash', $convHash) `
        -WorkingDirectory $PSScriptRoot `
        -WindowStyle Hidden | Out-Null
} catch {
    Write-HealthCode $pluginRoot 'pre_hook_error'
} finally {
    Write-Output '{"decision":"allow"}'
    exit 0
}
