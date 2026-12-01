<#
.SYNOPSIS
    Ajoute l'entree de clic droit Windows "Ouvrir dans Paseo" (dossiers, fond de dossier et Bureau), sans droits administrateur.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$label = "Ouvrir dans Paseo"
$installDir = Join-Path $env:LOCALAPPDATA "paseo-context-menu"
$sourceVbs = Join-Path $PSScriptRoot "open-in-paseo.vbs"
$targetVbs = Join-Path $installDir "open-in-paseo.vbs"

function Find-PaseoExe {
    $candidates = @(
        "C:\Program Files\Paseo\Paseo.exe",
        (Join-Path $env:LOCALAPPDATA "Programs\Paseo\Paseo.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\paseo\Paseo.exe")
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    $uninstallRoots = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    foreach ($root in $uninstallRoots) {
        $entry = Get-ItemProperty $root -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like "Paseo*" } |
            Select-Object -First 1
        if ($entry) {
            if ($entry.InstallLocation) {
                $p = Join-Path $entry.InstallLocation "Paseo.exe"
                if (Test-Path -LiteralPath $p) { return $p }
            }
            if ($entry.DisplayIcon) {
                $p = ($entry.DisplayIcon -split ',')[0].Trim().Trim('"')
                if (Test-Path -LiteralPath $p) { return $p }
            }
        }
    }
    return $null
}

$paseoExe = Find-PaseoExe
if (-not $paseoExe) {
    throw "Paseo.exe est introuvable. Installez Paseo puis relancez ce script."
}
if (-not (Test-Path -LiteralPath $sourceVbs)) {
    throw "Lanceur introuvable : $sourceVbs"
}

New-Item -ItemType Directory -Path $installDir -Force | Out-Null
$vbsContent = (Get-Content -LiteralPath $sourceVbs -Raw) -replace "__PASEO_EXE_PATH__", $paseoExe
Set-Content -LiteralPath $targetVbs -Value $vbsContent -Encoding ASCII

$icon = "`"$paseoExe`",0"
$entries = @(
    @{ Path = "HKCU:\Software\Classes\Directory\shell\OpenInPaseo";            Cmd = "wscript.exe `"$targetVbs`" `"%1`"" },
    @{ Path = "HKCU:\Software\Classes\Directory\Background\shell\OpenInPaseo"; Cmd = "wscript.exe `"$targetVbs`" `"%V`"" },
    @{ Path = "HKCU:\Software\Classes\DesktopBackground\shell\OpenInPaseo";    Cmd = "wscript.exe `"$targetVbs`" `"%V`"" }
)

foreach ($e in $entries) {
    $cmdKey = Join-Path $e.Path "command"
    New-Item -Path $e.Path -Force | Out-Null
    New-Item -Path $cmdKey -Force | Out-Null
    Set-ItemProperty -Path $e.Path -Name "(default)" -Value $label
    Set-ItemProperty -Path $e.Path -Name "Icon" -Value $icon
    Set-ItemProperty -Path $cmdKey -Name "(default)" -Value $e.Cmd
}

Write-Host "[OK] Menu clic droit '$label' installe -> $paseoExe" -ForegroundColor Green
Write-Host "     Disponible sur les dossiers, le fond des dossiers et le Bureau (Windows 11 : Afficher plus d'options / Shift + clic droit)." -ForegroundColor Cyan
