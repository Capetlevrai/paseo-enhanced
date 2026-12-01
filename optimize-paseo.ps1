<#
.SYNOPSIS
    Accelere le demarrage de Paseo sous Windows de facon sure, atomique et reversible.
.DESCRIPTION
    1. Active `settings.daemon.keepRunningAfterQuit = true` dans `%APPDATA%\paseo\desktop-settings.json`
       (uniquement si Paseo est ferme sauf -Force ; UTF-8 sans BOM, ecriture atomique avec sauvegarde .bak).
       Le daemon Paseo reste chaud entre deux ouvertures, evitant de recompiler les 20 plugins (~3 a 5 s gagnes).
    2. Purge les anciens journaux en rotation (`daemon.log.1`..`.10`) s'il y en a.
    3. Optionnel : `-EnableAutostart` / `-DisableAutostart` demarre uniquement le daemon Paseo
       silencieusement a l'ouverture de session Windows (aucune fenetre visible), afin que meme le
       premier lancement apres redemarrage soit rapide.
    4. `-Undo` remet `keepRunningAfterQuit` a `false` (et retire le demarrage automatique si `-All`).
#>
[CmdletBinding()]
param(
    [switch]$EnableAutostart,
    [switch]$DisableAutostart,
    [switch]$All,
    [switch]$Force,
    [switch]$Undo
)

$ErrorActionPreference = "Stop"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$paseoHome = if (-not [string]::IsNullOrWhiteSpace($env:PASEO_HOME)) {
    [System.IO.Path]::GetFullPath($env:PASEO_HOME.Trim().Trim('"'))
} else {
    Join-Path $env:USERPROFILE ".paseo"
}
$desktopSettingsPath = Join-Path $env:APPDATA "paseo\desktop-settings.json"
$runKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
$runName = "PaseoDaemon"
$autostartVbs = Join-Path $env:LOCALAPPDATA "paseo-enhanced\start-paseo-daemon.vbs"

function Find-PaseoCli {
    $cmd = Get-Command "paseo.cmd" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $candidates = @(
        "C:\Program Files\Paseo\resources\bin\paseo.cmd",
        (Join-Path $env:LOCALAPPDATA "Programs\Paseo\resources\bin\paseo.cmd")
    )
    foreach ($c in $candidates) {
        if (Test-Path -LiteralPath $c) { return $c }
    }
    return $null
}

function Write-FileAtomic([string]$Path, [string]$Content, [string]$Backup) {
    $tmp = "$Path.tmp.$([guid]::NewGuid().ToString('N'))"
    try {
        [System.IO.File]::WriteAllText($tmp, $Content, $utf8NoBom)
        if (Test-Path -LiteralPath $Path) { [System.IO.File]::Replace($tmp, $Path, $Backup) }
        else { [System.IO.File]::Move($tmp, $Path) }
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

$autostartOnly = ($EnableAutostart -or $DisableAutostart) -and (-not $All) -and (-not $Undo)

if ($EnableAutostart -or $DisableAutostart -or ($Undo -and $All)) {
    if ($EnableAutostart -and -not $Undo) {
        $paseoCli = Find-PaseoCli
        if (-not $paseoCli) {
            Write-Warning "paseo.cmd est introuvable ; demarrage automatique du daemon non active."
        } else {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $autostartVbs) | Out-Null
            $vbs = @"
Option Explicit
Dim sh
Set sh = CreateObject("WScript.Shell")
sh.Run """$paseoCli"" daemon start", 0, False
"@
            Set-Content -LiteralPath $autostartVbs -Value $vbs -Encoding ASCII
            Set-ItemProperty -Path $runKey -Name $runName -Value "wscript.exe `"$autostartVbs`""
            Write-Host "[OK] Demarrage silencieux du daemon Paseo active a l'ouverture de session (HKCU\...\Run\$runName)." -ForegroundColor Green
        }
    }
    if ($DisableAutostart -or ($Undo -and $All)) {
        Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $autostartVbs) {
            Remove-Item -LiteralPath $autostartVbs -Force -ErrorAction SilentlyContinue
        }
        Write-Host "[OK] Demarrage automatique du daemon Paseo desactive." -ForegroundColor Yellow
    }
    if ($autostartOnly) { return }
}

# 1. Set keepRunningAfterQuit in %APPDATA%\paseo\desktop-settings.json
$running = @(Get-Process -Name "Paseo" -ErrorAction SilentlyContinue)
$targetValue = if ($Undo) { $false } else { $true }

if (Test-Path -LiteralPath $desktopSettingsPath) {
    $origWriteTime = (Get-Item -LiteralPath $desktopSettingsPath).LastWriteTimeUtc
    $json = [System.IO.File]::ReadAllText($desktopSettingsPath, $utf8NoBom) | ConvertFrom-Json
    if ($null -eq $json.PSObject.Properties["settings"] -or $null -eq $json.settings) {
        $json | Add-Member -NotePropertyName "settings" -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    if ($null -eq $json.settings.PSObject.Properties["daemon"] -or $null -eq $json.settings.daemon) {
        $json.settings | Add-Member -NotePropertyName "daemon" -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    $curProp = $json.settings.daemon.PSObject.Properties["keepRunningAfterQuit"]
    $alreadySet = ($null -ne $curProp) -and ($curProp.Value -eq $targetValue)

    if ($alreadySet) {
        Write-Host "[OK] keepRunningAfterQuit est deja a $targetValue (aucune reecriture)." -ForegroundColor Cyan
    } elseif ($running.Count -gt 0 -and -not $Force) {
        Write-Host "[SKIP] desktop-settings.json non modifie car Paseo est ouvert (fermez Paseo ou passez -Force)." -ForegroundColor Yellow
    } else {
        $json.settings.daemon | Add-Member -NotePropertyName "keepRunningAfterQuit" -NotePropertyValue $targetValue -Force
        $serialized = $json | ConvertTo-Json -Depth 32
        $null = $serialized | ConvertFrom-Json
        if ((Get-Item -LiteralPath $desktopSettingsPath).LastWriteTimeUtc -ne $origWriteTime) {
            throw "desktop-settings.json a change pendant l'operation ; modification annulee."
        }
        Write-FileAtomic $desktopSettingsPath ($serialized + "`n") "$desktopSettingsPath.bak"
        Write-Host "[OK] keepRunningAfterQuit = $targetValue dans $desktopSettingsPath (sauvegarde : .bak)" -ForegroundColor Green
    }
} else {
    Write-Host "[SKIP] desktop-settings.json introuvable ($desktopSettingsPath). Ouvrez Paseo une premiere fois." -ForegroundColor Yellow
}

# 2. Clean rotated daemon log archives (daemon.log.1 .. .10) if any
if (-not $Undo -and (Test-Path -LiteralPath $paseoHome)) {
    $rotated = @(Get-ChildItem -LiteralPath $paseoHome -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^daemon\.log\.([1-9]|10)$' })
    $deleted = 0
    $freedBytes = 0L
    foreach ($f in $rotated) {
        $len = $f.Length
        try {
            Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            $deleted++
            $freedBytes += $len
        } catch {}
    }
    if ($deleted -gt 0) {
        Write-Host ("[OK] {0} journaux en rotation supprimes ({1:N1} Mo liberes)." -f $deleted, ($freedBytes / 1MB)) -ForegroundColor Green
    } else {
        Write-Host "[OK] Aucun journal en rotation (daemon.log.1..10) a purger." -ForegroundColor Cyan
    }
}
