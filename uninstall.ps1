<#
.SYNOPSIS
    Retire l'entree de clic droit Windows "Ouvrir dans Paseo" et son lanceur local.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$keys = @(
    "HKCU:\Software\Classes\Directory\shell\OpenInPaseo",
    "HKCU:\Software\Classes\Directory\Background\shell\OpenInPaseo",
    "HKCU:\Software\Classes\DesktopBackground\shell\OpenInPaseo"
)

foreach ($k in $keys) {
    if (Test-Path -LiteralPath $k) {
        Remove-Item -LiteralPath $k -Recurse -Force
    }
}

$installDir = Join-Path $env:LOCALAPPDATA "paseo-context-menu"
if (Test-Path -LiteralPath $installDir) {
    Remove-Item -LiteralPath $installDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "[OK] Menu clic droit 'Ouvrir dans Paseo' retire." -ForegroundColor Yellow
