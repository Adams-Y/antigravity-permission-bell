$ErrorActionPreference = 'SilentlyContinue'
$pluginRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')

try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    $rawInput = [Console]::In.ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($rawInput)) { return }

    $data = $rawInput | ConvertFrom-Json
    if ($null -eq $data) { return }

    $convId = [string]$data.conversationId
    if (-not (Test-SafeId $convId)) { return }

    # Clear pending states for this conversation on Stop (covers user reject/cancel)
    $convHash = Get-ShortSha256 $convId 32
    $convDir = Join-Path (Join-Path $pluginRoot 'state') $convHash
    if (Test-Path -LiteralPath $convDir) {
        foreach ($f in (Get-ChildItem -LiteralPath $convDir -Filter '*.json' -File)) {
            if ($f.Name -ne 'watcher.lock') {
                Remove-Item -LiteralPath $f.FullName -Force
            }
        }
    }

    $cfg = Get-SafeConfig $pluginRoot
    if ($cfg.enabled -and $cfg.stopSoundEnabled -and ($data.fullyIdle -eq $true) -and ($data.continuationActive -eq $false)) {
        $soundScript = Join-Path $PSScriptRoot 'test_sound.ps1'
        Start-Process -FilePath 'powershell.exe' `
            -ArgumentList @('-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-File', $soundScript, '-QuickBeep', '-SoundPath', $cfg.stopSoundPath) `
            -WorkingDirectory $PSScriptRoot `
            -WindowStyle Hidden | Out-Null
    }
} catch {
    Write-HealthCode $pluginRoot 'stop_hook_error'
} finally {
    Write-Output '{}'
    exit 0
}
