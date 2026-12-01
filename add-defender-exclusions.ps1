<#
.SYNOPSIS
    Ajoute des exclusions Windows Defender etroites pour accelerer le demarrage a froid de Paseo (demande UAC).
.DESCRIPTION
    Exclut uniquement les binaires signes de Paseo (Paseo.exe, app.asar, esbuild.exe, builtin-plugins)
    et les journaux ecrits en continu. Les dossiers de travail, pieces jointes et modeles restent scannes.
#>
param(
    # Resolved before elevation so UAC to a different admin account still targets the right user profile.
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
    Write-Host "Elevation administrateur requise pour configurer Windows Defender..." -ForegroundColor Yellow
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -PaseoInstallDir `"$PaseoInstallDir`" -PaseoHomeDir `"$PaseoHomeDir`" -PaseoAppDataLogsDir `"$PaseoAppDataLogsDir`""
    $p = Start-Process powershell.exe -Verb RunAs -ArgumentList $argList -Wait -PassThru
    exit $p.ExitCode
}

$paths = @(
    $PaseoInstallDir,
    (Join-Path $PaseoHomeDir "daemon.log*"),
    $PaseoAppDataLogsDir
)

foreach ($path in $paths) {
    $probe = $path -replace '\*$', ''
    if (Test-Path -Path "$probe*") {
        Add-MpPreference -ExclusionPath $path
        Write-Host "[OK] Exclusion Windows Defender ajoutee : $path" -ForegroundColor Green
    } else {
        Write-Host "[SKIP] Introuvable : $path" -ForegroundColor Yellow
    }
}

Write-Host "`nExclusions Paseo actives :" -ForegroundColor Cyan
(Get-MpPreference).ExclusionPath | Where-Object { $_ -match "Paseo|\\\.paseo" } | ForEach-Object { Write-Host "  - $_" }
