# Runs the local development version of KaanUtil Pro
$scriptPath = Join-Path $PSScriptRoot "scripts\start.ps1"
$executable = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
$currentPowerShell = Join-Path $PSHOME $executable
& $currentPowerShell -ExecutionPolicy Bypass -NoProfile -File $scriptPath

