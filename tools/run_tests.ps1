# Runs the headless Godot test suite.
# Requires GODOT_BIN to point at the Godot 4.7 console executable (see README).
# Fails if the runner reports failures, if Godot prints any script error (a GDScript runtime
# error aborts a test function without raising in the runner), or if objects or resources leak
# at exit (for example a reference cycle).
$ErrorActionPreference = 'Stop'

if (-not $env:GODOT_BIN -or -not (Test-Path -LiteralPath $env:GODOT_BIN -PathType Leaf)) {
    Write-Error "GODOT_BIN is not set or does not point to a file. Set it to the Godot 4.7 *_console.exe path."
    exit 2
}

$projectRoot = Split-Path -Parent $PSScriptRoot
# Godot writes errors to stderr; keep them as output lines instead of terminating (PowerShell 5.1).
$ErrorActionPreference = 'Continue'
# Import PNG assets first (M5A): a fresh clone has no .godot/imported cache. Takes a few seconds.
& $env:GODOT_BIN --headless --path $projectRoot --import 2>&1 | Out-Null
$output = & $env:GODOT_BIN --headless --path $projectRoot --script res://tests/run_tests.gd 2>&1 | ForEach-Object { "$_" }
$exitCode = $LASTEXITCODE
$output | ForEach-Object { Write-Host $_ }

$scriptErrors = @($output | Where-Object { $_ -match 'SCRIPT ERROR|Parse Error|Failed to load script|instances were leaked|resources still in use' })
if ($scriptErrors.Count -gt 0) {
    Write-Host "`nDetected $($scriptErrors.Count) script error or leak line(s); treating run as failed."
    if ($exitCode -eq 0) { $exitCode = 1 }
}
exit $exitCode
