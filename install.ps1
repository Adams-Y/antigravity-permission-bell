param(
    [string]$InstallDir = (Join-Path $env:USERPROFILE '.gemini\config\plugins\permission-bell'),
    [switch]$SkipBoost,
    [switch]$ForceConfig,
    [switch]$Lock
)

$ErrorActionPreference = 'Stop'
$repoRoot = $PSScriptRoot

Write-Output '=== antigravity-permission-bell installer ==='
Write-Output "Target directory: $InstallDir"

# Unlock existing installation if present
$existingLockScript = Join-Path (Join-Path $InstallDir 'scripts') 'acl_lock.ps1'
if (Test-Path -LiteralPath $existingLockScript -PathType Leaf) {
    Write-Output 'Existing installation detected; unlocking code files before update...'
    try {
        & $existingLockScript -Action Unlock
    } catch {
        Write-Warning "Could not unlock existing files automatically: $($_.Exception.Message)"
    }
}

$scriptsDir = Join-Path $InstallDir 'scripts'
$soundsDir = Join-Path $InstallDir 'sounds'
[System.IO.Directory]::CreateDirectory($InstallDir) | Out-Null
[System.IO.Directory]::CreateDirectory($scriptsDir) | Out-Null
[System.IO.Directory]::CreateDirectory($soundsDir) | Out-Null

# Copy root files
foreach ($file in @('plugin.json', 'hooks.json', 'README.md', 'LICENSE', 'config.example.json')) {
    $src = Join-Path $repoRoot $file
    if (Test-Path -LiteralPath $src -PathType Leaf) {
        Copy-Item -LiteralPath $src -Destination (Join-Path $InstallDir $file) -Force
    }
}

# Copy scripts
$srcScripts = Join-Path $repoRoot 'scripts'
Get-ChildItem -LiteralPath $srcScripts -Filter '*.ps1' -File | ForEach-Object {
    Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $scriptsDir $_.Name) -Force
}

# Generate boosted local UAC sound unless skipped
$boostedOk = $false
$installedBoostScript = Join-Path $scriptsDir 'boost_uac_sound.ps1'
if (-not $SkipBoost -and (Test-Path -LiteralPath $installedBoostScript -PathType Leaf)) {
    try {
        & $installedBoostScript
        $boostedOk = Test-Path -LiteralPath (Join-Path $soundsDir 'uac_loud.wav') -PathType Leaf
    } catch {
        Write-Warning "Could not boost Windows UAC WAV ($($_.Exception.Message)). Falling back to built-in Windows sounds."
    }
}

# Generate config.json if missing or -ForceConfig
$targetConfig = Join-Path $InstallDir 'config.json'
if ($ForceConfig -or -not (Test-Path -LiteralPath $targetConfig -PathType Leaf)) {
    $examplePath = Join-Path $InstallDir 'config.example.json'
    $cfgObj = [System.IO.File]::ReadAllText($examplePath, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
    $cfgObj.workspaceProfiles = [PSCustomObject]@{}
    if ($boostedOk) {
        foreach ($prop in $cfgObj.profiles.PSObject.Properties) {
            $prop.Value.firstSoundPath = 'uac_loud.wav'
            $prop.Value.repeatSoundPath = 'uac_loud.wav'
        }
    }
    $jsonOut = $cfgObj | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($targetConfig, $jsonOut, [System.Text.UTF8Encoding]::new($false))
    Write-Output "Created default config: $targetConfig"
} else {
    Write-Output "Preserved existing config: $targetConfig"
}

# Initialize SHA-256 manifest baseline
$installedLockScript = Join-Path $scriptsDir 'acl_lock.ps1'
& $installedLockScript -Action UpdateHash

if ($Lock) {
    & $installedLockScript -Action Lock
}

# Run self-check and audio test
$testScript = Join-Path $scriptsDir 'test_sound.ps1'
& $testScript

Write-Output ''
Write-Output 'Installation complete!'
Write-Output '[IMPORTANT] Antigravity caches hooks.json per conversation.'
Write-Output '            Please start a NEW Antigravity conversation for the plugin to take effect.'
Write-Output '[重要提示] Antigravity 会在对话初始化时缓存 hooks.json，请新开一个对话使其生效！'
Write-Output ''
Write-Output "Optional hardening (lock code files read-only): powershell -NoProfile -ExecutionPolicy Bypass -File `"$installedLockScript`" -Action Lock"
