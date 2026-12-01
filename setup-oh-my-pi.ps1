<#
.SYNOPSIS
    Configure Oh My Pi (omp) en mode leger par defaut dans Paseo sous Windows, sans toucher au plugin ia-locale.
.DESCRIPTION
    Paseo supporte nativement Oh My Pi (RPC v2) et la cle `command` dans `~/.paseo/config.json`.
    Ce script :
      1. Verifie `omp` (>= 16.3.9 requis par Paseo 0.18.x ; 19.x recommande) et previent si plusieurs
         `omp` coexistent dans le PATH. S'il est absent ou casse, l'installe via Bun (sauf -SkipInstall).
      2. Installe le profil leger par defaut (`eco.yml`) dans `%LOCALAPPDATA%\paseo-enhanced\oh-my-pi\`,
         totalement isole de `~/.omp/agent/config.yml` et du plugin `ia-locale` (`%LOCALAPPDATA%\CapetLocal`).
      3. Met a jour uniquement `agents.providers.omp` dans `~/.paseo/config.json` (ecriture atomique,
         UTF-8 sans BOM, sauvegarde `.bak`, idempotent) en activant le profil leger par defaut :
         8 outils essentiels (`read,bash,edit,write,grep,glob,web_search,ask`) + `--no-lsp` + `--config eco.yml`.
         Passez `-Full` pour revenir aux 16 outils complets d'Oh My Pi.
      4. Recharge la configuration du daemon Paseo (`paseo reload`) s'il tourne.
.PARAMETER Tools
    Liste d'outils Oh My Pi a activer (defaut : read,bash,edit,write,grep,glob,web_search,ask).
.PARAMETER Full
    Desactive le profil leger : retire notre `command` gere de `agents.providers.omp` pour utiliser
    Oh My Pi avec tous ses outils d'origine.
.PARAMETER SkipInstall
    N'installe ni Bun ni omp (verifie seulement l'installation existante).
.PARAMETER Remove
    Retire notre `command` gere et desactive `agents.providers.omp` dans `~/.paseo/config.json`.
    Ne touche ni a `ia-locale` (`capet-local`) ni aux autres fournisseurs, et ne desinstalle pas `omp`.
#>
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Tools = "read,bash,edit,write,grep,glob,web_search,ask",
    [switch]$Full,
    [switch]$SkipInstall,
    [switch]$Remove
)

$ErrorActionPreference = "Stop"
$MinBun = [version]"1.4.4"
$MinOmp = [version]"16.3.9"
$MaxJsonDepth = 30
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

function Get-CommandPath([string]$Name) {
    $cmd = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

function Find-PaseoCli {
    $onPath = Get-CommandPath "paseo.cmd"
    if ($onPath) { return $onPath }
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

function Get-JsonDepth($Node) {
    if ($Node -is [System.Management.Automation.PSCustomObject]) {
        $max = 0
        foreach ($p in $Node.PSObject.Properties) { $d = Get-JsonDepth $p.Value; if ($d -gt $max) { $max = $d } }
        return 1 + $max
    }
    if ($Node -is [System.Collections.IList]) {
        $max = 0
        foreach ($v in $Node) { $d = Get-JsonDepth $v; if ($d -gt $max) { $max = $d } }
        return 1 + $max
    }
    return 0
}

function Get-BunVersion([string]$Bun) {
    $r = Invoke-Native $Bun @("--version")
    $m = [regex]::Match($r.Output, '\d+\.\d+\.\d+')
    if ($r.Code -ne 0 -or -not $m.Success) { throw "bun --version a echoue : $($r.Output)" }
    return [version]$m.Value
}

function Assert-Omp {
    $all = @(Get-Command omp -All -CommandType Application -ErrorAction SilentlyContinue |
        ForEach-Object { [System.IO.Path]::GetFullPath($_.Source) } | Select-Object -Unique)
    if ($all.Count -eq 0) { throw "omp est introuvable dans le PATH." }
    $first = $all[0]
    $r = Invoke-Native $first @("--version")
    $m = [regex]::Match($r.Output, '(?:omp/)?(\d+\.\d+\.\d+)')
    if ($r.Code -ne 0 -or -not $m.Success) { throw "omp ($first) ne repond pas a --version : $($r.Output)" }
    $ver = [version]$m.Groups[1].Value
    $kind = if ($first -match '\\\.bun\\') { "paquet Bun" } else { "executable autonome" }
    $others = @($all | Select-Object -Skip 1)
    if ($others.Count -gt 0) {
        Write-Warning ("Plusieurs omp sur ce PC. Paseo lancera le premier du PATH : $first ($kind, $ver). Autre(s) : " + ($others -join " ; "))
    }
    if ($ver -lt $MinOmp) {
        $how = if ($kind -eq "paquet Bun") { "bun install -g @oh-my-pi/pi-coding-agent (Bun >= $MinBun)" } else { "omp update" }
        throw "omp $ver est trop ancien pour Paseo ($MinOmp minimum). Mettez-le a jour avec : $how"
    }
    Write-Host "[OK] omp $ver ($kind : $first)" -ForegroundColor Green
}

function Test-IsManagedCommand($Cmd) {
    if ($null -eq $Cmd) { return $false }
    $arr = @($Cmd)
    if ($arr.Count -eq 0) { return $false }
    foreach ($item in $arr) {
        if ([string]$item -match 'paseo-enhanced[/\\]oh-my-pi[/\\]eco\.yml') { return $true }
    }
    return $false
}

function Install-EcoConfig {
    $srcEco = Join-Path (Join-Path $PSScriptRoot "oh-my-pi") "eco.yml"
    if (-not (Test-Path -LiteralPath $srcEco)) {
        throw "Fichier du profil leger introuvable : $srcEco"
    }
    $destDir = Join-Path $env:LOCALAPPDATA "paseo-enhanced\oh-my-pi"
    New-Item -ItemType Directory -Force -Path $destDir | Out-Null
    $destEco = Join-Path $destDir "eco.yml"
    $want = [System.IO.File]::ReadAllText($srcEco, $utf8NoBom)
    $cur = if (Test-Path -LiteralPath $destEco) { [System.IO.File]::ReadAllText($destEco, $utf8NoBom) } else { $null }
    if ($cur -cne $want) {
        Write-FileAtomic $destEco $want ($destEco + ".bak")
    }
    return ($destEco -replace '\\', '/')
}

# ---------------------------------------------------------------- 1..2 verify/install omp & eco.yml
$ecoPath = $null
if (-not $Remove) {
    if ([string]::IsNullOrWhiteSpace($Tools) -or ($Tools -notmatch '^[A-Za-z0-9_,]+$')) {
        throw "Parametre -Tools invalide (noms d'outils separes par des virgules) : '$Tools'"
    }
    if (-not $SkipInstall) {
        $omp = Get-CommandPath "omp"
        $ompOk = $false
        if ($omp) { $r = Invoke-Native $omp @("--version"); $ompOk = ($r.Code -eq 0 -and $r.Output -match '\d+\.\d+\.\d+') }
        if (-not $ompOk) {
            $bun = Get-CommandPath "bun"
            if (-not $bun) { throw "omp est absent et Bun est introuvable pour l'installer. Installez Bun (https://bun.sh) ou omp puis relancez." }
            $bunVer = Get-BunVersion $bun
            if ($bunVer -lt $MinBun) {
                Write-Host "[..] Bun $bunVer < $MinBun : bun upgrade" -ForegroundColor Cyan
                $r = Invoke-Native $bun @("upgrade")
                if ($r.Code -ne 0) { throw "bun upgrade a echoue : $($r.Output)" }
            }
            Write-Host "[..] Installation d'omp via Bun..." -ForegroundColor Cyan
            $r = Invoke-Native $bun @("install", "-g", "@oh-my-pi/pi-coding-agent")
            if ($r.Code -ne 0) { throw "Installation d'omp echouee : $($r.Output)" }
        }
    }
    Assert-Omp

    if (-not $Full) {
        $ecoPath = Install-EcoConfig
        Write-Host "[OK] Profil leger installe (%LOCALAPPDATA%\paseo-enhanced\oh-my-pi\eco.yml)" -ForegroundColor Green
    }
}

# ---------------------------------------------------------------- 3 update ~/.paseo/config.json
if (-not (Test-Path -LiteralPath $configPath)) {
    throw "config.json de Paseo introuvable ($configPath). Ouvrez Paseo une premiere fois (ou lancez paseo onboard) avant d'executer ce script."
}

$origWriteTime = (Get-Item -LiteralPath $configPath).LastWriteTimeUtc
$json = [System.IO.File]::ReadAllText($configPath, $utf8NoBom) | ConvertFrom-Json
if ($null -eq $json -or $json -isnot [System.Management.Automation.PSCustomObject]) {
    throw "config.json est vide ou invalide : $configPath"
}
$depth = Get-JsonDepth $json
if ($depth -gt $MaxJsonDepth) {
    throw "config.json est trop imbrique ($depth niveaux > $MaxJsonDepth) ; modification annulee."
}
$before = $json | ConvertTo-Json -Depth 32 -Compress

if ($null -eq $json.PSObject.Properties["agents"] -or $null -eq $json.agents) {
    $json | Add-Member -NotePropertyName "agents" -NotePropertyValue ([pscustomobject]@{}) -Force
}
if ($null -eq $json.agents.PSObject.Properties["providers"] -or $null -eq $json.agents.providers) {
    $json.agents | Add-Member -NotePropertyName "providers" -NotePropertyValue ([pscustomobject]@{}) -Force
}

$ompProp = $json.agents.providers.PSObject.Properties["omp"]
$ompCfg = if ($null -ne $ompProp -and $null -ne $ompProp.Value) { $ompProp.Value } else { $null }

if ($Remove) {
    if ($null -eq $ompCfg) {
        Write-Host "[OK] Aucune entree agents.providers.omp : rien a retirer." -ForegroundColor Cyan
    } else {
        $cmdProp = $ompCfg.PSObject.Properties["command"]
        if ($null -ne $cmdProp -and (Test-IsManagedCommand $cmdProp.Value)) {
            $ompCfg.PSObject.Properties.Remove("command")
        }
        $ompCfg | Add-Member -NotePropertyName "enabled" -NotePropertyValue $false -Force
    }
} else {
    if ($null -eq $ompCfg) {
        $ompCfg = [pscustomobject]@{ enabled = $true }
        $json.agents.providers | Add-Member -NotePropertyName "omp" -NotePropertyValue $ompCfg -Force
    } else {
        $ompCfg | Add-Member -NotePropertyName "enabled" -NotePropertyValue $true -Force
    }

    $cmdProp = $ompCfg.PSObject.Properties["command"]
    $hasCmd = ($null -ne $cmdProp -and $null -ne $cmdProp.Value)
    if ($Full) {
        if ($hasCmd -and (Test-IsManagedCommand $cmdProp.Value)) {
            $ompCfg.PSObject.Properties.Remove("command")
        } elseif ($hasCmd) {
            Write-Warning "Commande personnalisee conservee sur agents.providers.omp malgre -Full."
        }
    } else {
        $desiredCmd = @("omp", "--no-lsp", "--tools", $Tools, "--config", $ecoPath)
        if (-not $hasCmd -or (Test-IsManagedCommand $cmdProp.Value)) {
            $ompCfg | Add-Member -NotePropertyName "command" -NotePropertyValue $desiredCmd -Force
        } else {
            Write-Warning "Commande personnalisee deja presente sur agents.providers.omp ; profil leger non applique automatiquement."
        }
    }
}

$after = $json | ConvertTo-Json -Depth 32 -Compress
if ($after -ceq $before) {
    Write-Host "[OK] ~/.paseo/config.json deja a jour : aucune reecriture." -ForegroundColor Cyan
} else {
    $serialized = $json | ConvertTo-Json -Depth 32
    $null = $serialized | ConvertFrom-Json
    if ((Get-Item -LiteralPath $configPath).LastWriteTimeUtc -ne $origWriteTime) {
        throw "config.json a change pendant l'operation ; modification annulee."
    }
    Write-FileAtomic $configPath ($serialized + "`n") "$configPath.bak"
    if ($Remove) {
        Write-Host "[OK] Profil leger retire et agents.providers.omp desactive (sauvegarde : config.json.bak)." -ForegroundColor Yellow
    } else {
        $modeLabel = if ($Full) { "profil complet (-Full)" } else { "profil leger par defaut" }
        Write-Host "[OK] Paseo -> agents.providers.omp mis a jour ($modeLabel). Sauvegarde : config.json.bak" -ForegroundColor Green
    }
}

# ---------------------------------------------------------------- 4 reload Paseo daemon live
$paseoCli = Find-PaseoCli
if ($paseoCli) {
    $r = Invoke-Native $paseoCli @("reload")
    if ($r.Code -eq 0) {
        Write-Host "[OK] Daemon Paseo recharge a chaud (paseo reload)." -ForegroundColor Green
    } else {
        Write-Host "[INFO] paseo reload non applique (daemon arrete ?). Relancez Paseo pour activer la config." -ForegroundColor Yellow
    }
} else {
    Write-Host "[INFO] paseo.cmd introuvable : redemarrez Paseo si l'app est ouverte." -ForegroundColor Yellow
}
