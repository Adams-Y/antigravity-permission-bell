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
    $callId = if ($data.toolCall) { [string]$data.toolCall.id } else { '' }
    if (-not (Test-SafeId $convId) -or -not (Test-SafeId $callId)) { return }

    $convHash = Get-ShortSha256 $convId 32
    $callHash = Get-ShortSha256 $callId 32
    $stateFile = Join-Path (Join-Path (Join-Path $pluginRoot 'state') $convHash) "$callHash.json"
    if (Test-Path -LiteralPath $stateFile) {
        Remove-Item -LiteralPath $stateFile -Force
    }
} catch {
    Write-HealthCode $pluginRoot 'post_hook_error'
} finally {
    Write-Output '{}'
    exit 0
}
