# Builds <name>_<version>.zip straight into the Factorio mods folder, where the
# game loads it from and where it can be picked up for upload to mods.factorio.com.
# Usage: powershell -File package.ps1 [-OutputDir <dir>]
param(
    [string]$OutputDir = (Join-Path $env:APPDATA 'Factorio\mods')
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

$infoPath = Join-Path $root 'info.json'
if (-not (Test-Path -LiteralPath $infoPath)) { throw "info.json not found in $root" }
$info = Get-Content -LiteralPath $infoPath -Raw | ConvertFrom-Json

$name = $info.name
$version = $info.version
if (-not $name) { throw 'info.json is missing "name"' }
if (-not $version) { throw 'info.json is missing "version"' }
if ($name -notmatch '^[a-z0-9][a-z0-9_-]*$') { throw "Invalid mod name '$name' (lowercase letters, digits, - and _ only)" }
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "Version '$version' is not in major.minor.patch form" }
if (-not $info.factorio_version) { throw 'info.json is missing "factorio_version"' }

$folder = "${name}_${version}"
$zipPath = Join-Path $OutputDir "$folder.zip"

# Collect payload: info.json, all Lua scripts, locale tree, optional thumbnail.
$files = @()
$files += Get-Item -LiteralPath $infoPath
$files += Get-ChildItem -LiteralPath $root -Filter '*.lua' -File -Recurse |
    Where-Object { $_.FullName -notmatch '\\(dist|\.git)\\' }
$localeDir = Join-Path $root 'locale'
if (Test-Path -LiteralPath $localeDir) {
    $files += Get-ChildItem -LiteralPath $localeDir -File -Recurse
} else {
    Write-Warning 'locale directory not found'
}
$thumbnail = Get-ChildItem -LiteralPath $root -File |
    Where-Object { $_.Name -ieq 'thumbnail.png' } |
    Select-Object -First 1
if ($thumbnail) {
    $files += $thumbnail
}

$changelog = Join-Path $root 'changelog.txt'
if (Test-Path -LiteralPath $changelog -PathType Leaf) {
    $files += Get-Item -LiteralPath $changelog
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

if (-not (Test-Path -LiteralPath $OutputDir -PathType Container)) { throw "Mods folder not found: $OutputDir" }

# Only one version of a mod should sit in the mods folder at a time.
Get-ChildItem -LiteralPath $OutputDir -Filter "${name}_*.zip" -File |
    Where-Object { $_.FullName -ne $zipPath } | ForEach-Object {
        Write-Output "Removing old version: $($_.Name)"
        Remove-Item -LiteralPath $_.FullName -Force
    }
Get-ChildItem -LiteralPath $OutputDir -Directory |
    Where-Object { $_.Name -eq $name -or $_.Name -like "${name}_*" } | ForEach-Object {
        Write-Warning "Unpacked mod folder '$($_.Name)' found in $OutputDir - remove it, it conflicts with the zip"
    }

if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $files) {
        $rel = $file.FullName.Substring($root.Length).TrimStart('\').Replace('\', '/')
        if ($file.Name -ieq 'thumbnail.png') {
            $rel = 'thumbnail.png'
        }
        # Entry names use forward slashes regardless of PowerShell version.
        $entry = $zip.CreateEntry("$folder/$rel", [System.IO.Compression.CompressionLevel]::Optimal)
        $out = $entry.Open()
        $in = [System.IO.File]::OpenRead($file.FullName)
        try { $in.CopyTo($out) } finally { $in.Dispose(); $out.Dispose() }
    }
} finally {
    $zip.Dispose()
}

Write-Output "Built $zipPath"
Write-Output "Contents:"
$check = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $check.Entries | ForEach-Object { Write-Output "  $($_.FullName) ($($_.Length) bytes)" }
} finally {
    $check.Dispose()
}
Write-Output 'Restart Factorio to pick up the rebuilt mod.'
