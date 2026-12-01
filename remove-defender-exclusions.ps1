<#
.SYNOPSIS
    Retire les exclusions Windows Defender ajoutees par add-defender-exclusions.ps1 (demande UAC).
#>
param(
    [string]$PaseoInstallDir,
    [string]$PaseoHomeDir,
    [string]$PaseoAppDataLogsDir
)

$ErrorActionPreference = "Stop"

if (-not $PaseoInstallDir) {
    $candidates = @(
        "C:\Program Files\Paseo",
        (Join-Path $env:LOCALAPPDATA "Programs\Paseo"),
        (Join-Path $env:LOCALAPPDATA "Programs\paseo")
    )
    $PaseoInstallDir = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $PaseoInstallDir) { $PaseoInstallDir = "C:\Program Files\Paseo" }
}
if (-not $PaseoHomeDir) {
    $PaseoHomeDir = if ($env:PASEO_HOME -and $env:PASEO_HOME.Trim()) {
        [System.IO.Path]::GetFullPath($env:PASEO_HOME.Trim().Trim('"'))
    } else {
        Join-Path $env:USERPROFILE ".paseo"
    }
}
if (-not $PaseoAppDataLogsDir) {
    $PaseoAppDataLogsDir = Join-Path $env:APPDATA "paseo\logs"
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator
)
if (-not $isAdmin) {
    Write-Host "Elevation administrateur requise pour retirer les exclusions Windows Defender..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -PaseoInstallDir `"$PaseoInstallDir`" -PaseoHomeDir `"$PaseoHomeDir`" -PaseoAppDataLogsDir `"$PaseoAppDataLogsDir`""
    $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $p.ExitCode
}

$paths = @(
    $PaseoInstallDir,
    (Join-Path $PaseoHomeDir "daemon.log*"),
    $PaseoAppDataLogsDir
)

$current = @((Get-MpPreference).ExclusionPath)
foreach ($path in $paths) {
    if ($current -contains $path) {
        Remove-MpPreference -ExclusionPath $path
        Write-Host "[OK] Exclusion Windows Defender retiree : $path" -ForegroundColor Yellow
    } else {
        Write-Host "[SKIP] Absente : $path" -ForegroundColor Cyan
    }
}
