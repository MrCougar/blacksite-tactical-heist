# Release packaging (developer tool, not part of the game build).
# Exports the "Windows Desktop" preset (single exe, data embedded, icon and version metadata via
# rcedit, see docs/DEVELOPMENT.md), adds the licences, notices and the
# player readme, and zips the folder. Requires GODOT_BIN and the Godot export templates for the
# same Godot version.  Usage: powershell -File tools/release/package.ps1 [-Version 1.0.0]
param([string]$Version = "1.0.0")
$ErrorActionPreference = "Stop"
if (-not $env:GODOT_BIN) { throw "Set GODOT_BIN to the Godot console executable." }
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
$name = "Blacksite-v$Version-windows-x64"
$build = Join-Path $root "build"
$stage = Join-Path $build $name
$zip = Join-Path $build "$name.zip"
New-Item -ItemType Directory -Force $build | Out-Null
Set-Content -Path (Join-Path $build ".gdignore") -Value "" -Encoding ascii  # keep exports out of the project import
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
if (Test-Path $zip) { Remove-Item -Force $zip }
New-Item -ItemType Directory -Force $stage | Out-Null
& $env:GODOT_BIN --headless --path . --export-release "Windows Desktop" "build/$name/Blacksite.exe"
if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $stage "Blacksite.exe"))) { throw "Export failed." }
& $env:GODOT_BIN --headless --path . --script res://tools/release/write_notices.gd -- (Join-Path $stage "THIRD_PARTY_NOTICES.txt")
if ($LASTEXITCODE -ne 0) { throw "Notices failed." }
Copy-Item "tools/release/README.txt" (Join-Path $stage "README.txt")
Copy-Item "LICENSE" (Join-Path $stage "LICENSE.txt")
Copy-Item "LICENSING.md" (Join-Path $stage "LICENSING.txt")
Compress-Archive -Path $stage -DestinationPath $zip
$size = (Get-Item $zip).Length
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash
"Package: $zip"
"Size: {0:N1} MB ({1} bytes)" -f ($size / 1MB), $size
"SHA256: $hash"