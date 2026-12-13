param(
    [string]$SourcePath = (Join-Path $env:SystemRoot 'Media\Windows User Account Control.wav'),
    [string]$OutputPath = '',
    [double]$TargetPeak = 0.98,
    [double]$MaxGain = 6.0
)

$ErrorActionPreference = 'Stop'
$pluginRoot = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path (Join-Path $pluginRoot 'sounds') 'uac_loud.wav'
}

if ($TargetPeak -lt 0.1) { $TargetPeak = 0.1 }
if ($TargetPeak -gt 0.99) { $TargetPeak = 0.99 }
if ($MaxGain -lt 1.0) { $MaxGain = 1.0 }
if ($MaxGain -gt 20.0) { $MaxGain = 20.0 }

if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
    throw "Source WAV file not found: $SourcePath"
}

$bytes = [System.IO.File]::ReadAllBytes($SourcePath)
if ($bytes.Length -lt 44) {
    throw "Invalid WAV file (too small): $SourcePath"
}

$riff = [System.Text.Encoding]::ASCII.GetString($bytes, 0, 4)
$wave = [System.Text.Encoding]::ASCII.GetString($bytes, 8, 4)
if ($riff -ne 'RIFF' -or $wave -ne 'WAVE') {
    throw "Invalid RIFF/WAVE header in: $SourcePath"
}

$fmtFound = $false
$audioFormat = 0
$bitsPerSample = 0
$dataOffset = -1
$dataSize = 0

$offset = 12
while ($offset + 8 -le $bytes.Length) {
    $chunkId = [System.Text.Encoding]::ASCII.GetString($bytes, $offset, 4)
    $chunkSize = [BitConverter]::ToUInt32($bytes, $offset + 4)
    $payloadOffset = $offset + 8

    if ($payloadOffset + $chunkSize -gt $bytes.Length) {
        break
    }

    if ($chunkId -eq 'fmt ' -and $chunkSize -ge 16) {
        $fmtFound = $true
        $audioFormat = [BitConverter]::ToUInt16($bytes, $payloadOffset)
        $bitsPerSample = [BitConverter]::ToUInt16($bytes, $payloadOffset + 14)
    } elseif ($chunkId -eq 'data') {
        $dataOffset = $payloadOffset
        $dataSize = [int]$chunkSize
        break
    }

    $pad = $chunkSize % 2
    $offset = $payloadOffset + [int]$chunkSize + [int]$pad
}

if (-not $fmtFound -or $dataOffset -lt 0) {
    throw "Missing fmt or data chunk in WAV file: $SourcePath"
}
if ($audioFormat -ne 1 -or $bitsPerSample -ne 16) {
    throw "Unsupported WAV format (expected 16-bit PCM, got audioFormat=$audioFormat, bitsPerSample=$bitsPerSample)."
}

$sampleCount = [int][Math]::Floor($dataSize / 2)
$peak = 0
for ($i = 0; $i -lt $sampleCount; $i++) {
    $pos = $dataOffset + ($i * 2)
    $sample = [BitConverter]::ToInt16($bytes, $pos)
    $absVal = if ($sample -eq [Int16]::MinValue) { 32768 } else { [Math]::Abs([int]$sample) }
    if ($absVal -gt $peak) { $peak = $absVal }
}

if ($peak -le 0) {
    throw "Source WAV contains silence only: $SourcePath"
}

$targetInt = [Math]::Floor(32767.0 * $TargetPeak)
$gain = [Math]::Min($MaxGain, $targetInt / [double]$peak)
if ($gain -lt 1.0) { $gain = 1.0 }

$outBytes = New-Object byte[] $bytes.Length
[Array]::Copy($bytes, $outBytes, $bytes.Length)

for ($i = 0; $i -lt $sampleCount; $i++) {
    $pos = $dataOffset + ($i * 2)
    $sample = [BitConverter]::ToInt16($bytes, $pos)
    $scaled = [int][Math]::Round([double]$sample * $gain)
    if ($scaled -gt 32767) { $scaled = 32767 }
    elseif ($scaled -lt -32768) { $scaled = -32768 }
    $s16 = [Int16]$scaled
    $outBytes[$pos] = [byte]($s16 -band 0xFF)
    $outBytes[$pos + 1] = [byte](($s16 -shr 8) -band 0xFF)
}

$outDir = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outDir) -and -not (Test-Path -LiteralPath $outDir)) {
    [System.IO.Directory]::CreateDirectory($outDir) | Out-Null
}

$tmpPath = "$OutputPath.tmp.$PID.$([Guid]::NewGuid().ToString('N').Substring(0,8))"
try {
    [System.IO.File]::WriteAllBytes($tmpPath, $outBytes)
    if (Test-Path -LiteralPath $OutputPath) {
        [System.IO.File]::Replace($tmpPath, $OutputPath, $null)
    } else {
        [System.IO.File]::Move($tmpPath, $OutputPath)
    }
} catch [System.UnauthorizedAccessException] {
    if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
    throw "Access denied writing to '$OutputPath'. If the plugin is locked, run: scripts\acl_lock.ps1 -Action Unlock"
} catch {
    if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
    throw
}

$gainStr = [Math]::Round($gain, 2).ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture)
Write-Output "Generated $OutputPath (peak: $peak -> $targetInt, gain: ${gainStr}x)"
