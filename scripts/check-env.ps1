<#
.SYNOPSIS
  Read-only environment check for dsh-whale-sight.

.DESCRIPTION
  Reports whether the plugin can find ffmpeg, ffprobe, yt-dlp and curl, which path
  it would actually use, and whether the plugin files are present. It installs
  nothing, downloads nothing and changes nothing.

  Resolution order matches the plugin: an explicit parameter, then the DSH_FFMPEG /
  DSH_FFPROBE environment variable, then PATH.

.PARAMETER Ffmpeg
  Explicit ffmpeg.exe path to report as the effective one.

.PARAMETER Ffprobe
  Explicit ffprobe.exe path to report as the effective one.

.EXAMPLE
  .\check-env.ps1

.EXAMPLE
  .\check-env.ps1 -Ffmpeg 'C:\tools\ffmpeg\bin\ffmpeg.exe' -Ffprobe 'C:\tools\ffmpeg\bin\ffprobe.exe'
#>
[CmdletBinding()]
param(
  [string]$Ffmpeg = '',
  [string]$Ffprobe = ''
)

$ErrorActionPreference = 'Stop'

$pluginRoot = Split-Path -Parent $PSScriptRoot
$failures = 0

function Write-Head([string]$text) { Write-Host ''; Write-Host $text; Write-Host ('-' * $text.Length) }

function Find-Command([string]$name) {
  $cmd = Get-Command $name -ErrorAction SilentlyContinue
  if ($cmd) { return $cmd.Source }
  return $null
}

function Show-Row([string]$name, [string]$value, [string]$hint) {
  if ($value) { Write-Host ('  [ok]    {0,-14} {1}' -f $name, $value) }
  else { Write-Host ('  [--]    {0,-14} {1}' -f $name, $hint) }
}

function Test-Tool([string]$label, [string]$path, [switch]$Required, [string]$VersionArg = '-version') {
  if (-not $path) {
    if ($Required) { $script:failures += 1; Write-Host ('  [FAIL]  {0,-14} not found' -f $label) }
    else { Write-Host ('  [skip]  {0,-14} not found (optional)' -f $label) }
    return
  }
  if (-not (Test-Path -LiteralPath $path)) {
    $script:failures += 1
    Write-Host ('  [FAIL]  {0,-14} {1} (path does not exist)' -f $label, $path)
    return
  }
  try {
    $first = & $path $VersionArg 2>$null | Select-Object -First 1
    if (-not $first) { throw 'no version line' }
    Write-Host ('  [ok]    {0,-14} {1}' -f $label, $path)
    Write-Host ('          {0}' -f $first)
  } catch {
    $script:failures += 1
    Write-Host ('  [FAIL]  {0,-14} {1} (cannot run: {2})' -f $label, $path, $_.Exception.Message)
  }
}

Write-Host 'dsh-whale-sight environment check (read-only)'
Write-Host ('plugin root: {0}' -f $pluginRoot)

Write-Head 'ffmpeg / ffprobe'
$effectiveFfmpeg = if ($Ffmpeg) { $Ffmpeg } elseif ($env:DSH_FFMPEG) { $env:DSH_FFMPEG } else { Find-Command 'ffmpeg' }
$effectiveFfprobe = if ($Ffprobe) { $Ffprobe } elseif ($env:DSH_FFPROBE) { $env:DSH_FFPROBE } else { Find-Command 'ffprobe' }
Test-Tool 'ffmpeg' $effectiveFfmpeg -Required
Test-Tool 'ffprobe' $effectiveFfprobe -Required
if ($env:DSH_FFMPEG) { Write-Host ('  note: DSH_FFMPEG={0}' -f $env:DSH_FFMPEG) }
if ($env:DSH_FFPROBE) { Write-Host ('  note: DSH_FFPROBE={0}' -f $env:DSH_FFPROBE) }

Write-Head 'optional download tools'
$ytdlp = Find-Command 'yt-dlp.exe'
if (-not $ytdlp) { $ytdlp = Find-Command 'yt-dlp' }
Test-Tool 'yt-dlp' $ytdlp -VersionArg '--version'
Test-Tool 'curl' (Find-Command 'curl.exe') -VersionArg '--version'

Write-Head 'node'
$node = Find-Command 'node.exe'
if (-not $node) { $node = Find-Command 'node' }
if ($node) {
  $version = & $node -v 2>$null
  $major = 0
  if ($version -match '^v(\d+)\.') { $major = [int]$Matches[1] }
  if ($major -ge 20) { Show-Row 'node' ("{0} ({1})" -f $node, $version) '' }
  else { $failures += 1; Write-Host ('  [FAIL]  {0,-14} {1} (need v20 or newer)' -f 'node', $version) }
} else {
  $failures += 1
  Write-Host ('  [FAIL]  {0,-14} not found' -f 'node')
}

Write-Head 'plugin files'
$expected = @('index.js', 'lib\ffmpeg.js', 'scripts\audio-tag.py', 'scripts\install-engines.ps1', 'cordis.patch.yml')
foreach ($item in $expected) {
  $path = Join-Path $pluginRoot $item
  if (Test-Path -LiteralPath $path) { Write-Host ('  [ok]    {0}' -f $item) }
  else { $failures += 1; Write-Host ('  [FAIL]  {0} missing' -f $item) }
}

Write-Head 'next steps'
Write-Host '  Missing ffmpeg/ffprobe? Run the explicit installer, nothing is downloaded without a switch:'
Write-Host '    .\install-engines.ps1 -DryRun      # print the plan only'
Write-Host '    .\install-engines.ps1 -FFmpeg      # download, verify sha256, extract'
Write-Host '  Then set ffmpegPath / ffprobePath in the profile config, or set DSH_FFMPEG / DSH_FFPROBE,'
Write-Host '  and restart DSH.'
Write-Host '  yt-dlp and curl are optional: they are only used for non-Bilibili URLs and Bilibili downloads.'

Write-Host ''
if ($failures -gt 0) {
  Write-Host ("RESULT: FAIL ({0} problem(s))" -f $failures)
  exit 1
}
Write-Host 'RESULT: PASS'
exit 0
