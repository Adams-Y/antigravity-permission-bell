param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('UpdateHash', 'VerifyHash', 'Lock', 'Unlock')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
$pluginRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'common.ps1')

$codeItems = @(
    (Join-Path $pluginRoot 'plugin.json'),
    (Join-Path $pluginRoot 'hooks.json'),
    (Join-Path $pluginRoot 'scripts'),
    (Join-Path $pluginRoot 'sounds')
)

switch ($Action) {
    'UpdateHash' {
        $manifestDir = Join-Path $pluginRoot 'manifest'
        Ensure-Directory $manifestDir
        $manifestFile = Join-Path $manifestDir 'manifest.sha256'
        $lines = @()
        foreach ($rel in @('plugin.json', 'hooks.json')) {
            $p = Join-Path $pluginRoot $rel
            if (Test-Path -LiteralPath $p -PathType Leaf) {
                $h = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()
                $lines += "$h  $rel"
            }
        }
        $scriptsDir = Join-Path $pluginRoot 'scripts'
        if (Test-Path -LiteralPath $scriptsDir) {
            foreach ($f in (Get-ChildItem -LiteralPath $scriptsDir -File | Sort-Object Name)) {
                $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
                $lines += "$h  scripts\$($f.Name)"
            }
        }
        [System.IO.File]::WriteAllLines($manifestFile, $lines, [System.Text.UTF8Encoding]::new($false))
        Write-Output "Updated $manifestFile ($($lines.Count) entries)."
    }
    'VerifyHash' {
        $ok = Test-ManifestHashes $pluginRoot
        Write-Output "VerifyHash: $ok"
        if (-not $ok) { exit 1 }
    }
    'Lock' {
        $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        foreach ($item in $codeItems) {
            if (Test-Path -LiteralPath $item) {
                if ((Get-Item -LiteralPath $item).PSIsContainer) {
                    & icacls $item /deny "${user}:(OI)(CI)(WD,AD,DE,DC)" | Out-Null
                } else {
                    & icacls $item /deny "${user}:(WD,AD,DE)" | Out-Null
                }
            }
        }
        Write-Output 'Locked code files (read/execute kept, WRITE_DAC preserved for unlock).'
    }
    'Unlock' {
        $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        foreach ($item in $codeItems) {
            if (Test-Path -LiteralPath $item) {
                & icacls $item /remove:d $user | Out-Null
            }
        }
        Write-Output 'Unlocked code files.'
    }
}
