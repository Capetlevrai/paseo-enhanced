<#
.SYNOPSIS
    Installe (ou retire avec -Remove) le plugin Paseo "Nouveau chat" (Windows) : bouton entre "Nouvel espace de travail" et "Historique" ouvrant Bureau\Paseo.
#>
[CmdletBinding()]
param(
    [switch]$Remove
)

$ErrorActionPreference = "Stop"

$pluginId = "paseo-quick-chat"
$srcDir = Join-Path (Join-Path $PSScriptRoot "plugins") $pluginId
$destDir = Join-Path $env:LOCALAPPDATA "paseo-enhanced\plugins\$pluginId"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$paseoHome = if (-not [string]::IsNullOrWhiteSpace($env:PASEO_HOME)) {
    [System.IO.Path]::GetFullPath($env:PASEO_HOME.Trim().Trim('"'))
} else {
    Join-Path $env:USERPROFILE ".paseo"
}
$configPath = Join-Path $paseoHome "config.json"

function Invoke-Native {
    param([string]$File, [string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $out = (& $File @Arguments 2>&1 | Out-String).Trim()
        return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $out }
    } finally {
        $ErrorActionPreference = $prev
    }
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

$paseo = Find-PaseoCli
if (-not $paseo) {
    throw "paseo.cmd est introuvable. Installez Paseo puis relancez ce script."
}

if ($Remove) {
    $r = Invoke-Native $paseo @("plugin", "remove", $pluginId)
    if ($r.Code -eq 0) {
        Write-Host "[OK] Plugin '$pluginId' retire de Paseo." -ForegroundColor Yellow
        $null = Invoke-Native $paseo @("restart")
    } else {
        Write-Host "[INFO] Plugin '$pluginId' deja absent de Paseo ($($r.Output))." -ForegroundColor Cyan
    }
    if (Test-Path -LiteralPath $destDir) {
        Remove-Item -LiteralPath $destDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    return
}

if (-not (Test-Path -LiteralPath (Join-Path $srcDir "paseo-plugin.json"))) {
    throw "Sources du plugin introuvables : $srcDir"
}

if (-not (Test-Path -LiteralPath $configPath)) {
    throw "config.json de Paseo introuvable ($configPath). Ouvrez Paseo une premiere fois avant d'executer ce script."
}

# 1. Ensure third-party plugins are enabled and plugin is registered in ~/.paseo/config.json
$needsRestart = $false
$json = [System.IO.File]::ReadAllText($configPath, $utf8NoBom) | ConvertFrom-Json
$beforeCfg = $json | ConvertTo-Json -Depth 32 -Compress

$peProp = $json.PSObject.Properties["pluginsEnabled"]
if ($null -eq $peProp -or $peProp.Value -ne $true) {
    $json | Add-Member -NotePropertyName "pluginsEnabled" -NotePropertyValue $true -Force
    Write-Host "[OK] Plugins tiers actives dans ~/.paseo/config.json (pluginsEnabled: true)." -ForegroundColor Green
    $needsRestart = $true
}

# 2. Mirror plugin source to %LOCALAPPDATA%\paseo-enhanced\plugins\paseo-quick-chat
if (Test-Path -LiteralPath $destDir) {
    Remove-Item -LiteralPath $destDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destDir) | Out-Null
Copy-Item -Path $srcDir -Destination $destDir -Recurse -Force
Write-Host "[OK] Fichiers du plugin copies dans $destDir" -ForegroundColor Green

# 3. Ensure plugin entry exists in ~/.paseo/config.json (works even when Paseo daemon is stopped)
if ($null -eq $json.PSObject.Properties["plugins"] -or $null -eq $json.plugins) {
    $json | Add-Member -NotePropertyName "plugins" -NotePropertyValue ([pscustomobject]@{}) -Force
}
$pluginProp = $json.plugins.PSObject.Properties[$pluginId]
$desiredEntry = [pscustomobject]@{
    source  = "directory"
    path    = $destDir
    enabled = $true
}
if ($null -eq $pluginProp -or $null -eq $pluginProp.Value -or $pluginProp.Value.path -cne $destDir -or $pluginProp.Value.enabled -ne $true) {
    $json.plugins | Add-Member -NotePropertyName $pluginId -NotePropertyValue $desiredEntry -Force
    $needsRestart = $true
}

$afterCfg = $json | ConvertTo-Json -Depth 32 -Compress
if ($afterCfg -cne $beforeCfg) {
    $serialized = $json | ConvertTo-Json -Depth 32
    $null = $serialized | ConvertFrom-Json
    Write-FileAtomic $configPath ($serialized + "`n") "$configPath.bak"
    Write-Host "[OK] Plugin '$pluginId' enregistre dans ~/.paseo/config.json." -ForegroundColor Green
}

# 4. Reload or restart Paseo daemon if currently running
$status = Invoke-Native $paseo @("status")
if ($status.Code -ne 0) {
    Write-Host "[OK] Paseo est ferme : le plugin '$pluginId' se chargera automatiquement au prochain lancement de Paseo." -ForegroundColor Cyan
    return
}

if ($needsRestart) {
    Write-Host "[..] Redemarrage du daemon Paseo pour charger le plugin..." -ForegroundColor Cyan
    $r = Invoke-Native $paseo @("restart")
    if ($r.Code -ne 0) {
        Write-Warning "paseo restart a retourne $($r.Code) : $($r.Output). Redemarrez Paseo manuellement."
    } else {
        Write-Host "[OK] Daemon Paseo redemarre." -ForegroundColor Green
    }
} else {
    $r2 = Invoke-Native $paseo @("plugin", "reload", $pluginId)
    if ($r2.Code -ne 0) {
        Write-Host "[..] Rechargement simple impossible, redemarrage du daemon Paseo..." -ForegroundColor Cyan
        $null = Invoke-Native $paseo @("restart")
    } else {
        Write-Host "[OK] Plugin '$pluginId' recharge dans Paseo." -ForegroundColor Green
    }
}

Start-Sleep -Seconds 2
$check = Invoke-Native $paseo @("plugin", "ls", $pluginId)
Write-Host $check.Output
Write-Host "     Le bouton 'Nouveau chat' apparait entre 'Nouvel espace de travail' et 'Historique' (rechargez/redemarrez la fenetre Paseo si besoin)." -ForegroundColor Cyan
