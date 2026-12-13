param(
    [switch]$QuickBeep,
    [string]$SoundPath = ''
)

$ErrorActionPreference = 'SilentlyContinue'
$pluginRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')

if ($QuickBeep) {
    $target = if ([string]::IsNullOrWhiteSpace($SoundPath)) { 'Windows Exclamation.wav' } else { $SoundPath }
    Invoke-SafeSoundPlay -PluginRoot $pluginRoot -RawPath $target | Out-Null
    exit 0
}

Write-Output '=== permission-bell self-check ==='
$cfg = Get-SafeConfig $pluginRoot
Write-Output ("Enabled: " + $cfg.enabled)
Write-Output ("DefaultProfile: " + $cfg.defaultProfile)
Write-Output ("WatchedTools: " + ($cfg.watchedTools -join ', '))

$hashOk = Test-ManifestHashes $pluginRoot
Write-Output ("ManifestHashCheck: " + $hashOk)

$testWav = $cfg.profiles[$cfg.defaultProfile].repeatSoundPath
$resolved = Resolve-SafeWavPath -PluginRoot $pluginRoot -RawPath $testWav
Write-Output ("ResolvedWav: " + $(if ($resolved) { $resolved } else { 'FALLBACK_SYSTEM_SOUND' }))
$played = Invoke-SafeSoundPlay -PluginRoot $pluginRoot -RawPath $testWav
Write-Output ("SoundPlayResult: " + $played)

$healthPath = Join-Path (Join-Path $pluginRoot 'logs') 'health.txt'
if (Test-Path -LiteralPath $healthPath) {
    Write-Output 'Recent health.txt:'
    Get-Content -LiteralPath $healthPath -Tail 5
} else {
    Write-Output 'health.txt: clean (no errors recorded)'
}
