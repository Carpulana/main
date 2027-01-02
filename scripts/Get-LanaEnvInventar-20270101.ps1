#Requires -Version 7
<#
.SYNOPSIS
    Lana KI – ENV-Inventar v2 (nur lesend, R0). Nachfolger von Get-LanaEnvBereitstellung-20261220.ps1.

.DESCRIPTION
    Lauf 1 (20.12.2026) ergab über 5.000 Einzelzeilen, weil der ENV-Ordner ganze Profil-Kopien
    (AppData, .ssh, Microsoft\Protect usw.) enthält. v2 fasst zusammen:

    Teil A  Kanonische Dateien env\*.env, Widersprüche, Doppelte. Alle übrigen Dateien je Ordner
            zusammengefasst, mit Zählung kritischer Kategorien. Variablen, die nur in ENV-artigen
            Alt-/Sammeldateien stehen (keine Programmdateien), mit Anzahl der Fundstellen.
            Fehlerbehebung: v1 las '$NurAlt.Count' als Schlüssel 'Count' – deshalb blieb die Liste leer.
    Teil E  Exposition: liegt env in einem Sync-Ordner, gibt es Cloud-Platzhalter, wer hat Zugriff (ACL).
    Teil B  Cloudflare-Worker-Secret-Namen (Readback 20.12.2026) gegen kanonische Dateien.
    Teil D  SSH-Aliasse aus .ssh\config (nur Projekt, Regel 21.12.2026) – nur Alias, HostName, User, Port.
    Teil C  Knoten per SSH, nur wenn -Knoten angegeben ist (Aliasse aus Teil D).

    Werte werden nie ausgegeben. Vergleich je Wert per SHA-256 im Arbeitsspeicher.
    Geschrieben, verschoben oder übertragen wird nichts.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaEnvInventar-20270101.ps1"
.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaEnvInventar-20270101.ps1" -Knoten alias1,alias2
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string]$ProjektStamm = 'C:\Carpuncle Cloud\Lana KI',
    [string[]]$Knoten = @(),
    [switch]$OhneSsh,
    [ValidateRange(3, 60)][int]$TimeoutSek = 10
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Script:Zaehler = [ordered]@{}
$Knoten = @($Knoten | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

function Write-Abschnitt([string]$Titel) {
    Write-Host ''
    Write-Host ('=' * 100) -ForegroundColor DarkGray
    Write-Host "  $Titel" -ForegroundColor Cyan
    Write-Host ('=' * 100) -ForegroundColor DarkGray
}

function Write-Befund([string]$Status, [string]$Text) {
    $farbe = switch ($Status) {
        'OK'              { 'Green' }
        'GLEICH'          { 'Green' }
        'NUR LESEN'       { 'Gray' }
        'WIDERSPRUCH'     { 'Red' }
        'ABWEICHEND'      { 'Red' }
        'FEHLGESCHLAGEN'  { 'Red' }
        'SECRET_RISK'     { 'Magenta' }
        'FEHLT'           { 'Yellow' }
        'NICHT AUSGEFÜHRT'{ 'DarkYellow' }
        default           { 'Yellow' }
    }
    if (-not $Script:Zaehler.Contains($Status)) { $Script:Zaehler[$Status] = 0 }
    $Script:Zaehler[$Status]++
    Write-Host ('{0,-17} ' -f $Status) -NoNewline -ForegroundColor $farbe
    Write-Host $Text
}

function Hide-Geheimnis([string]$Name) {
    # Variablennamen: Zeichenketten maskieren, die wie ein Schlüssel aussehen. GROSS_MIT_UNTERSTRICH bleibt lesbar.
    return [regex]::Replace($Name, '[A-Za-z0-9_\-]{28,}', { param($m) if ($m.Value -cmatch '^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$') { $m.Value } else { 'xxxxxx…[REDACTED, Länge ' + $m.Value.Length + ']' } })
}

function Hide-Pfad([string]$Pfad) {
    # Pfade: nur Segmente maskieren, die wie ein Schlüssel aussehen (lang, ohne Trenner, Groß-/Kleinbuchstaben
    # und Ziffern gemischt, oder lange Hex-Kette). Ordnernamen mit Bindestrich, Punkt oder Leerzeichen bleiben lesbar.
    $teile = $Pfad -split '[\\/]'
    $neu = foreach ($t in $teile) {
        $basis = [IO.Path]::GetFileNameWithoutExtension($t)
        $base64artig = $basis.Length -ge 28 -and $basis -cmatch '^[A-Za-z0-9_+=]+$' -and $basis -cmatch '[a-z]' -and $basis -cmatch '[A-Z]' -and $basis -match '[0-9]'
        $hexartig = $basis -match '^[0-9a-fA-F]{40,}$'
        if ($base64artig -or $hexartig) { 'xxxxxx…[REDACTED, Länge ' + $t.Length + ']' } else { $t }
    }
    return ($neu -join '\')
}

function Get-WertHash([string]$Wert) {
    if ([string]::IsNullOrEmpty($Wert)) { return 'LEER' }
    $b = [Text.Encoding]::UTF8.GetBytes($Wert)
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($b)).ToLowerInvariant()
}

function Read-EnvDatei([string]$Pfad) {
    $liste = [System.Collections.Generic.List[object]]::new()
    foreach ($l in [IO.File]::ReadAllLines($Pfad)) {
        $m = [regex]::Match($l, '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$')
        if (-not $m.Success) { continue }
        $v = $m.Groups[2].Value
        if ($v.Length -ge 2 -and (($v[0] -eq '"' -and $v[-1] -eq '"') -or ($v[0] -eq "'" -and $v[-1] -eq "'"))) {
            $v = $v.Substring(1, $v.Length - 2)
        }
        $liste.Add([pscustomobject]@{ Name = $m.Groups[1].Value; Hash = (Get-WertHash $v) })
        $v = $null
    }
    return , $liste
}

# Kritische Kategorien (nur Pfad-/Namensmuster, Inhalte werden dafür nicht gelesen)
$Kategorien = [ordered]@{
    'SSH-Privatschlüssel'         = { param($r, $n) ($r -match '\\\.ssh\\' -and $n -notmatch '\.pub$|^known_hosts|^config|^authorized_keys') -or $n -match '^id_(rsa|ed25519|ecdsa|dsa)$' }
    'Windows-DPAPI/Anmeldedaten'  = { param($r, $n) $r -match '\\Microsoft\\(Protect|Credentials|Vault|Crypto|SystemCertificates)\\' }
    'Token-/OAuth-Caches'         = { param($r, $n) $n -match '(?i)msal|access_tokens\.db|^adc\.json$|^\.boto$|oauth\.json|\.age$|secrets\.json$|^\.npmrc$|TokenCache|bridge-token$|buddy-tokens' -or $r -match '(?i)\\credentials\\default\.json$|bitwarden-cli\\data\.json$' }
    'Schlüssel/Zertifikate/Cloud' = { param($r, $n) $n -match '(?i)\.(pem|p12|pfx|dpapi|kdbx|asc)$|rootkey\.csv|api-key.*\.csv|googleusercontent\.com\.json$' }
    'Notfall-/Wiederherstellung'  = { param($r, $n) $n -match '(?i)recovery|backup.?codes|emergency.?kit|sso-backup' }
    'ENV-Kopien'                  = { param($r, $n) $n -match '(?i)(^|\.)env($|\.)|\.env\.|secrets\.md$|runtime_keys|^combined' }
    'Browser-/App-Profildaten'    = { param($r, $n) $n -match '^(Local State|Vpn Tokens.*)$' -or $r -match '\\EBWebView\\|\\User Data\\' }
}
$ProgrammPfad = '(?i)\\(AppData|node_modules|\.venv|site-packages|\.cache|\.codex\\\.tmp|\.claude\\plugins|\.agents|rpm|dotnet|Extensions)\\'
$EnvArtig = '(?i)(^|\.)env($|\.)|\.env\.|\.bak$|\.bak-|^secrets\.md$|runtime_keys|\.conf$|\.txt$'

Write-Host ''
Write-Host 'Lana KI – ENV-Inventar v2 (R0, nur lesend, schreibt und überträgt nichts)' -ForegroundColor Cyan
Write-Host ("Rechner: {0} | Zeit: {1:yyyy-MM-dd HH:mm:ss} | PowerShell {2}" -f [Environment]::MachineName, (Get-Date), $PSVersionTable.PSVersion) -ForegroundColor DarkGray

# =====================================================================================
# TEIL A – ENV-Ordner
# =====================================================================================
Write-Abschnitt 'TEIL A – ENV-Ordner (nur Datei- und Variablennamen)'

$EnvPfad = Join-Path $ProjektStamm 'env'
if (-not (Test-Path -LiteralPath $EnvPfad -PathType Container)) {
    Write-Befund 'FEHLGESCHLAGEN' "ENV-Ordner nicht gefunden: $EnvPfad – Abbruch."
    return
}
$envVoll = [IO.Path]::GetFullPath($EnvPfad).TrimEnd('\', '/')

$alleDateien = @(Get-ChildItem -LiteralPath $EnvPfad -File -Recurse -Force -ErrorAction SilentlyContinue)
$kanonisch = [System.Collections.Generic.List[object]]::new()
$sonstige  = [System.Collections.Generic.List[object]]::new()
foreach ($d in $alleDateien) {
    $obenauf = ([IO.Path]::GetDirectoryName($d.FullName).TrimEnd('\', '/') -eq $envVoll)
    if ($obenauf -and $d.Extension -eq '.env' -and $d.Name -notin @('.env', 'combined.env')) { $kanonisch.Add($d) }
    else { $sonstige.Add($d) }
}
$summeMB = ($alleDateien | Measure-Object Length -Sum).Sum / 1MB
Write-Befund 'NUR LESEN' ("ENV-Ordner: {0:N0} Dateien, {1:N1} MB, davon {2} kanonisch, {3:N0} sonstige." -f $alleDateien.Count, $summeMB, $kanonisch.Count, $sonstige.Count)

$Lokal = @{}
Write-Host ''
Write-Host 'Kanonische Laufzeitquellen (env\<anbieter>.env):' -ForegroundColor White
Write-Host ('  {0,-32} {1,9} {2,6}  {3}' -f 'Datei', 'Variablen', 'leer', 'geändert') -ForegroundColor DarkGray
foreach ($d in ($kanonisch | Sort-Object Name)) {
    $vars = Read-EnvDatei $d.FullName
    $leer = @($vars | Where-Object { $_.Hash -eq 'LEER' }).Count
    Write-Host ('  {0,-32} {1,9} {2,6}  {3:yyyy-MM-dd HH:mm}' -f (Hide-Pfad $d.Name), $vars.Count, $leer, $d.LastWriteTime)
    foreach ($v in $vars) {
        if (-not $Lokal.ContainsKey($v.Name)) { $Lokal[$v.Name] = [System.Collections.Generic.List[object]]::new() }
        $Lokal[$v.Name].Add([pscustomobject]@{ Datei = $d.Name; Hash = $v.Hash })
    }
}
Write-Befund 'NUR LESEN' ("{0} kanonische Dateien, {1} verschiedene Variablennamen." -f $kanonisch.Count, $Lokal.get_Count())

Write-Host ''
Write-Host 'Mehrfach definierte Variablen in kanonischen Dateien:' -ForegroundColor White
$doppeltNamen = [System.Collections.Generic.List[string]]::new()
foreach ($name in ($Lokal.Keys | Sort-Object)) {
    $f = $Lokal[$name]
    if ($f.Count -lt 2) { continue }
    $dateien = ($f | ForEach-Object { $_.Datei } | Sort-Object -Unique) -join ', '
    $werte = @($f | Where-Object { $_.Hash -ne 'LEER' } | ForEach-Object { $_.Hash } | Sort-Object -Unique)
    if ($werte.Count -gt 1) {
        Write-Befund 'WIDERSPRUCH' ("{0}: {1} verschiedene Werte in {2}." -f (Hide-Geheimnis $name), $werte.Count, $dateien)
    } else {
        $doppeltNamen.Add(("{0} ({1})" -f (Hide-Geheimnis $name), $dateien))
    }
}
if ($doppeltNamen.Count) {
    Write-Befund 'DOPPELT' ("{0} Variablen mehrfach mit gleichem Wert:" -f $doppeltNamen.Count)
    foreach ($z in $doppeltNamen) { Write-Host "                  $z" -ForegroundColor DarkGray }
}
if ($Lokal.ContainsKey('TOKENPLUS_MANAGEMENT_API_KEY')) {
    Write-Befund 'HINWEIS' 'TOKENPLUS_MANAGEMENT_API_KEY: Verwaltungsschlüssel – nur für einen Verwaltungsadapter, nie als Modellschlüssel.'
}

# Übrige Dateien je Ordner zusammenfassen
Write-Host ''
Write-Host 'Übrige Dateien im ENV-Ordner, je Ordner zusammengefasst:' -ForegroundColor White
$Gruppen = [ordered]@{}
$NurAlt = @{}
foreach ($d in ($sonstige | Sort-Object FullName)) {
    $rel = [IO.Path]::GetRelativePath($EnvPfad, $d.FullName)
    $seg = $rel -split '[\\/]'
    $gruppe = if ($seg.Count -eq 1) { '(oberste Ebene)' } elseif ($seg.Count -ge 3 -and $seg[0] -eq '.trash') { $seg[0] + '\' + $seg[1] } else { $seg[0] }
    if (-not $Gruppen.Contains($gruppe)) {
        $Gruppen[$gruppe] = [pscustomobject]@{ Dateien = 0; Bytes = [long]0; Neueste = [datetime]::MinValue; Kat = [ordered]@{}; Unter = @{}; Beispiele = [System.Collections.Generic.List[string]]::new() }
    }
    $g = $Gruppen[$gruppe]
    $g.Dateien++; $g.Bytes += $d.Length
    if ($d.LastWriteTime -gt $g.Neueste) { $g.Neueste = $d.LastWriteTime }
    if ($seg.Count -ge 3) { $u = $seg[1]; if (-not $g.Unter.ContainsKey($u)) { $g.Unter[$u] = 0 }; $g.Unter[$u]++ }
    $relBs = '\' + ($rel -replace '/', '\')
    foreach ($k in $Kategorien.Keys) {
        if (& $Kategorien[$k] $relBs $d.Name) {
            if (-not $g.Kat.Contains($k)) { $g.Kat[$k] = 0 }
            $g.Kat[$k]++
            if ($k -ne 'Browser-/App-Profildaten' -and $g.Beispiele.Count -lt 6) { $g.Beispiele.Add((Hide-Pfad $rel)) }
            break
        }
    }
    # Variablen nur aus ENV-artigen Dateien außerhalb von Programm-/Profilverzeichnissen auswerten
    if ($d.Name -match $EnvArtig -and $relBs -notmatch $ProgrammPfad -and $d.Length -le 2MB) {
        foreach ($v in (Read-EnvDatei $d.FullName)) {
            if ($Lokal.ContainsKey($v.Name)) { continue }
            if (-not $NurAlt.ContainsKey($v.Name)) { $NurAlt[$v.Name] = [System.Collections.Generic.List[string]]::new() }
            if (-not $NurAlt[$v.Name].Contains($rel)) { $NurAlt[$v.Name].Add($rel) }
        }
    }
}
foreach ($name in $Gruppen.Keys) {
    $g = $Gruppen[$name]
    $kritisch = @($g.Kat.Keys | Where-Object { $_ -ne 'Browser-/App-Profildaten' })
    $status = if ($kritisch.Count) { 'SECRET_RISK' } else { 'HINWEIS' }
    Write-Befund $status ("{0}: {1:N0} Dateien, {2:N1} MB, zuletzt geändert {3:yyyy-MM-dd}" -f (Hide-Pfad $name), $g.Dateien, ($g.Bytes / 1MB), $g.Neueste)
    if ($g.Kat.Count) {
        Write-Host ('                  Kategorien: ' + (($g.Kat.Keys | ForEach-Object { "{0} {1}" -f $_, $g.Kat[$_] }) -join ' | '))
    }
    if ($g.Unter.Count) {
        $top = $g.Unter.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 8
        Write-Host ('                  Unterordner: ' + (($top | ForEach-Object { "{0} ({1})" -f (Hide-Pfad $_.Key), $_.Value }) -join ', ')) -ForegroundColor DarkGray
    }
    foreach ($b in $g.Beispiele) { Write-Host "                  z. B. $b" -ForegroundColor DarkGray }
}

Write-Host ''
Write-Host 'Variablen, die NUR in ENV-artigen Alt-/Sammel-/Backup-Dateien stehen (nicht in env\*.env):' -ForegroundColor White
if ($NurAlt.get_Count() -eq 0) {
    Write-Befund 'OK' 'Keine.'
} else {
    foreach ($n in ($NurAlt.Keys | Sort-Object)) {
        $orte = $NurAlt[$n]
        $erst = Hide-Pfad ($orte | Sort-Object { $_.Length } | Select-Object -First 1)
        Write-Befund 'FEHLT' ("{0}  – {1} Fundstelle(n), z. B. {2}" -f (Hide-Geheimnis $n), $orte.Count, $erst)
    }
}

# =====================================================================================
# TEIL E – Exposition des ENV-Ordners
# =====================================================================================
Write-Abschnitt 'TEIL E – Exposition: Sync-Ordner, Cloud-Platzhalter, Zugriffsrechte'
$syncWurzeln = @(@($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer) | Where-Object { $_ } | Sort-Object -Unique)
$imSync = @($syncWurzeln | Where-Object { $envVoll.StartsWith($_.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase) })
if ($imSync.Count) { Write-Befund 'SECRET_RISK' ("ENV-Ordner liegt in einem OneDrive-Ordner: {0}" -f ($imSync -join ', ')) }
else { Write-Befund 'OK' ("ENV-Ordner liegt in keinem OneDrive-Ordner ({0} OneDrive-Wurzel(n) bekannt)." -f $syncWurzeln.Count) }
$platz = @($alleDateien | Where-Object { ([int]$_.Attributes -band (0x400 -bor 0x1000 -bor 0x40000 -bor 0x80000 -bor 0x100000 -bor 0x400000)) -ne 0 })
if ($platz.Count) { Write-Befund 'SECRET_RISK' ("{0} Dateien mit Cloud-/Reparse-Attributen (Sync-Platzhalter oder Verknüpfung), z. B. {1}" -f $platz.Count, (Hide-Pfad ([IO.Path]::GetRelativePath($EnvPfad, $platz[0].FullName)))) }
else { Write-Befund 'OK' 'Keine Datei mit Cloud-Platzhalter- oder Reparse-Attribut.' }
$cross = @($sonstige | Where-Object { $_.FullName -match '\\CrossDevice\\' })
if ($cross.Count) { Write-Befund 'SECRET_RISK' ("{0} Dateien stammen aus 'CrossDevice' (Smartphone-Verknüpfung) – ENV-Kopien lagen dort auf dem Telefonspeicher." -f $cross.Count) }
try {
    $acl = Get-Acl -LiteralPath $envVoll
    Write-Host ''
    Write-Host ("Zugriffsrechte {0} (Besitzer: {1}):" -f $envVoll, $acl.Owner) -ForegroundColor White
    foreach ($r in $acl.Access) {
        Write-Host ('  {0,-45} {1,-6} {2,-35} geerbt={3}' -f $r.IdentityReference, $r.AccessControlType, $r.FileSystemRights, $r.IsInherited)
    }
    $breit = @($acl.Access | Where-Object { $_.AccessControlType -eq 'Allow' -and "$($_.IdentityReference)" -match '(?i)\\(Benutzer|Users|Jeder|Everyone|Authentifizierte Benutzer|Authenticated Users)$|^(Jeder|Everyone)$' })
    if ($breit.Count) { Write-Befund 'SECRET_RISK' ("Breite Leserechte: {0}" -f (($breit | ForEach-Object { "$($_.IdentityReference)" }) -join ', ')) }
    else { Write-Befund 'OK' 'Keine Rechte für Benutzer/Jeder/Authentifizierte Benutzer.' }
} catch {
    Write-Befund 'NICHT AUSGEFÜHRT' ("ACL nicht lesbar: {0}" -f $_.Exception.Message)
}

# =====================================================================================
# TEIL D – SSH-Aliasse
# =====================================================================================
Write-Abschnitt 'TEIL D – SSH-Aliasse aus .ssh\config (nur Alias, HostName, User, Port)'
$ProjektSshConfig = Join-Path (Join-Path $ProjektStamm '.ssh') 'config'
$ProjektAliasse = @()
$ProjektConfigSicher = $false   # erst wahr, wenn die Projekt-Config ohne Include/Match vollständig gelesen wurde
function Split-SshArgumente([string]$Text) {
    # Wie OpenSSH: Leerzeichen trennen, "..." fasst zusammen, unquotiertes # am Argumentanfang beginnt einen Kommentar.
    $teile = [System.Collections.Generic.List[string]]::new()
    $sb = $null; $inQ = $false
    foreach ($c in $Text.ToCharArray()) {
        if ($inQ) { if ($c -eq '"') { $inQ = $false } else { [void]$sb.Append($c) }; continue }
        if ([char]::IsWhiteSpace($c)) { if ($null -ne $sb) { $teile.Add($sb.ToString()); $sb = $null }; continue }
        if ($c -eq '#' -and $null -eq $sb) { break }
        if ($null -eq $sb) { $sb = [System.Text.StringBuilder]::new() }
        if ($c -eq '"') { $inQ = $true } else { [void]$sb.Append($c) }
    }
    if ($null -ne $sb) { $teile.Add($sb.ToString()) }
    return , $teile
}
foreach ($cfg in @($ProjektSshConfig)) {   # Regel 21.12.2026: nur Projektordner, kein Benutzerprofil
    if (-not (Test-Path -LiteralPath $cfg -PathType Leaf)) { Write-Befund 'FEHLT' "$cfg nicht vorhanden."; continue }
    Write-Host ''
    Write-Host $cfg -ForegroundColor White
    $attr = [int](Get-Item -LiteralPath $cfg -Force).Attributes
    if (($attr -band (0x400 -bor 0x1000 -bor 0x40000 -bor 0x400000)) -ne 0) { Write-Befund 'NICHT AUSGEFÜHRT' 'Projekt-Config ist Reparse-Punkt oder Cloud-Platzhalter, nicht gelesen.'; continue }
    $eintraege = [System.Collections.Generic.List[object]]::new(); $akt = $null; $sonder = [System.Collections.Generic.List[string]]::new()
    foreach ($l in [IO.File]::ReadAllLines($cfg)) {
        $m = [regex]::Match($l, '^\s*([A-Za-z]+)(?:\s*=\s*|\s+)(.*)$')
        if (-not $m.Success) { continue }
        $k = $m.Groups[1].Value.ToLowerInvariant()
        if ($k -in 'include', 'match') { $sonder.Add($m.Groups[1].Value); continue }
        if ($k -notin 'host', 'hostname', 'user', 'port', 'proxyjump') { continue }
        $a = Split-SshArgumente $m.Groups[2].Value
        if ($a.Count -eq 0) { continue }
        if ($k -eq 'host') { $akt = [pscustomobject]@{ Host = ($a -join ' '); Muster = @($a); HostName = ''; User = ''; Port = ''; ProxyJump = '' }; $eintraege.Add($akt) }
        elseif ($akt) { switch ($k) { 'hostname' { if (-not $akt.HostName) { $akt.HostName = $a[0] } } 'user' { if (-not $akt.User) { $akt.User = $a[0] } } 'port' { if (-not $akt.Port) { $akt.Port = $a[0] } } 'proxyjump' { if (-not $akt.ProxyJump) { $akt.ProxyJump = $a[0] } } } }
    }
    if ($sonder.Count) {
        # Relative Include-Pfade löst OpenSSH unter ~/.ssh auf (Benutzerprofil), Match ändert die Zuordnung: nicht nachgebildet.
        Write-Befund 'NICHT AUSGEFÜHRT' ("Projekt-Config enthält {0}; Teil C verbindet deshalb nicht." -f (($sonder | Sort-Object -Unique) -join ', '))
    }
    if ($eintraege.Count -eq 0) { Write-Befund 'FEHLT' 'Keine Host-Einträge.'; continue }
    Write-Host ('  {0,-34} {1,-28} {2,-12} {3,-5} {4}' -f 'Host', 'HostName', 'User', 'Port', 'ProxyJump') -ForegroundColor DarkGray
    foreach ($e in $eintraege) { Write-Host ('  {0,-34} {1,-28} {2,-12} {3,-5} {4}' -f $e.Host, $e.HostName, $e.User, $e.Port, $e.ProxyJump) }
    if ($cfg -eq $ProjektSshConfig) {
        $ProjektAliasse = @($eintraege | ForEach-Object { $_.Muster } | Where-Object { $_ -notmatch '[*?!]' } | Sort-Object -Unique)
        $ProjektConfigSicher = $sonder.Count -eq 0
    }
}

# =====================================================================================
# TEIL B – Cloudflare-Worker-Secrets (Namen), Readback 20.12.2026
# =====================================================================================
Write-Abschnitt 'TEIL B – Cloudflare-Worker-Secrets (Namen, Readback 20.12.2026) gegen ENV-Ordner'
$WorkerSecrets = [ordered]@{
    'lana-ai-router'    = @('AZURE_AI_API_KEY', 'AZURE_AI_MODEL_DEPLOYMENT', 'AZURE_FOUNDRY_RESOURCE_ENDPOINT', 'DEEPSEEK_API_KEY', 'FIREWORKS_API_KEY', 'GCP_CLIENT_EMAIL', 'GCP_PRIVATE_KEY', 'GROQ_API_KEY', 'HF_TOKEN', 'NVIDIA_API_KEY', 'OPENROUTER_API_KEY', 'XAI_API_KEY')
    'lana-ki-auth'      = @('TOKEN_SIGNING_KEY')
    'lana-ki-chat'      = @('ADMIN_TOKEN', 'ANTHROPIC_API_KEY', 'FLEET_TOKEN', 'GEMINI_FREE_ROUTER_KEY', 'GOOGLE_SERVICE_ACCOUNT', 'MODEL_JOB_SIGNER')
    'lana-ki-mcp-proxy' = @('AGENT_TOKEN', 'FLEET_REPORT_TOKEN')
}
Write-Host 'Ohne Secrets: ai-gateway-proxy, embed-debugger, lana-ki-landing, lana-ki-landing-en-test, lana-memory.' -ForegroundColor DarkGray
Write-Host 'Werte von Worker-Secrets sind über die API nicht lesbar – verglichen wird nur, ob der Name im ENV-Ordner existiert.' -ForegroundColor DarkGray
foreach ($w in $WorkerSecrets.Keys) {
    $da = @($WorkerSecrets[$w] | Where-Object { $Lokal.ContainsKey($_) })
    $fehlt = @($WorkerSecrets[$w] | Where-Object { -not $Lokal.ContainsKey($_) })
    if ($fehlt.Count -eq 0) {
        Write-Befund 'OK' ("{0}: alle {1} Secret-Namen auch im ENV-Ordner." -f $w, $da.Count)
    } else {
        $alt = @($fehlt | Where-Object { $NurAlt.ContainsKey($_) })
        $txt = "{0}: {1} von {2} Secret-Namen fehlen in den kanonischen Dateien: {3}" -f $w, $fehlt.Count, $WorkerSecrets[$w].Count, ($fehlt -join ', ')
        if ($alt.Count) { $txt += " (davon in Altdateien: $($alt -join ', '))" }
        Write-Befund 'FEHLT' $txt
    }
}

# =====================================================================================
# TEIL C – Linux-Knoten: welche ENV-Dateien laden die Lana-Dienste?
# =====================================================================================
if ($OhneSsh) {
    Write-Abschnitt 'TEIL C – Linux-Knoten'
    Write-Befund 'NICHT AUSGEFÜHRT' 'Übersprungen (-OhneSsh).'
} elseif ($Knoten.Count -eq 0) {
    Write-Abschnitt 'TEIL C – Linux-Knoten'
    Write-Befund 'NICHT AUSGEFÜHRT' 'Keine Knoten angegeben. Aliasse aus Teil D wählen und erneut starten, z. B. -Knoten alias1,alias2,alias3'
} else {
    Write-Abschnitt 'TEIL C – Linux-Knoten (ssh BatchMode, nur lesend: Dienste, EnvironmentFiles, Variablenabgleich)'
    $ssh = Get-Command ssh -ErrorAction SilentlyContinue
    if (-not $ssh) {
        Write-Befund 'NICHT AUSGEFÜHRT' 'ssh nicht gefunden.'
    } else {
        # Remote-Befehl (Klartext: siehe Kommentar am Dateiende), Base64 gegen Quoting-Probleme.
        $b64 = 'ZWNobyAiSE9TVCAkKGhvc3RuYW1lY3RsIC0tc3RhdGljIDI+L2Rldi9udWxsIHx8IGhvc3RuYW1lKSIKZWNobyAiQkVOVVRaRVIgJChpZCAtdW4pIgpoYXNoZSgpIHsKICBmPSIkMSIKICB3aGlsZSBJRlM9IHJlYWQgLXIgbCB8fCBbIC1uICIkbCIgXTsgZG8KICAgIGw9JHtsIyQnXHhlZlx4YmJceGJmJ307IGw9JHtsJSQnXHInfQogICAgbDI9JChwcmludGYgJyVzJyAiJGwiIHwgc2VkIC1FICdzL15bWzpzcGFjZTpdXSooZXhwb3J0W1s6c3BhY2U6XV0rKT8vLycpCiAgICBwcmludGYgJyVzJyAiJGwyIiB8IGdyZXAgLUVxICdeW0EtWmEtel9dW0EtWmEtejAtOV9dKltbOnNwYWNlOl1dKj0nIHx8IGNvbnRpbnVlCiAgICBuPSQocHJpbnRmICclcycgIiRsMiIgfCBzZWQgLUUgJ3MvXihbQS1aYS16X11bQS1aYS16MC05X10qKS4qL1wxLycpCiAgICB2PSQocHJpbnRmICclcycgIiRsMiIgfCBzZWQgLUUgJ3MvXltBLVphLXpfXVtBLVphLXowLTlfXSpbWzpzcGFjZTpdXSo9W1s6c3BhY2U6XV0qLy87IHMvW1s6c3BhY2U6XV0rJC8vJykKICAgIGNhc2UgIiR2IiBpbiBcIipcIikgdj0ke3YjXCJ9OyB2PSR7diVcIn07OyBcJypcJykgdj0ke3YjXCd9OyB2PSR7diVcJ307OyBlc2FjCiAgICBpZiBbIC16ICIkdiIgXTsgdGhlbiBoPUxFRVI7IGVsc2UgaD0kKHByaW50ZiAnJXMnICIkdiIgfCBzaGEyNTZzdW0gfCBjdXQgLWMxLTY0KTsgZmkKICAgIGVjaG8gIlZBUiAkZiAkbiAkaCIKICBkb25lIDwgIiRmIgp9CnBydWVmZSgpIHsKICB1PSIkMSI7IGY9IiQyIgogIGlmIFsgISAtZSAiJGYiIF07IHRoZW4gZWNobyAiRU5WRklMRSAkdSAkZiBGRUhMVCI7IHJldHVybjsgZmkKICBpZiBbICEgLXIgIiRmIiBdOyB0aGVuIGVjaG8gIkVOVkZJTEUgJHUgJGYgVU5MRVNCQVIiOyByZXR1cm47IGZpCiAgZWNobyAiRU5WRklMRSAkdSAkZiBPSyIKICBoYXNoZSAiJGYiCn0KZm9yIHUgaW4gJChzeXN0ZW1jdGwgbGlzdC11bml0cyAtLXR5cGU9c2VydmljZSAtLWFsbCAtLW5vLWxlZ2VuZCAtLXBsYWluICdsYW5hKicgJ2NhcnB1KicgJ2xsYW1hKicgMj4vZGV2L251bGwgfCBhd2sgJ3twcmludCAkMX0nKTsgZG8KICBlY2hvICJVTklUICR1ICQoc3lzdGVtY3RsIGlzLWFjdGl2ZSAiJHUiIDI+L2Rldi9udWxsKSIKICBzeXN0ZW1jdGwgc2hvdyAiJHUiIC1wIEVudmlyb25tZW50RmlsZXMgLS12YWx1ZSAyPi9kZXYvbnVsbCB8IHNlZCAtRSAncy8gXChpZ25vcmVfZXJyb3JzPS4qXCkkLy8nIHwgd2hpbGUgSUZTPSByZWFkIC1yIGY7IGRvCiAgICBbIC1uICIkZiIgXSAmJiBwcnVlZmUgIiR1IiAiJGYiCiAgZG9uZQogIHdkPSQoc3lzdGVtY3RsIHNob3cgIiR1IiAtcCBXb3JraW5nRGlyZWN0b3J5IC0tdmFsdWUgMj4vZGV2L251bGwpCiAgaWYgWyAtbiAiJHdkIiBdICYmIFsgLWUgIiR3ZC8uZW52IiBdOyB0aGVuIHBydWVmZSAiJHUiICIkd2QvLmVudiI7IGZpCiAgc3lzdGVtY3RsIHNob3cgIiR1IiAtcCBFbnZpcm9ubWVudCAtLXZhbHVlIDI+L2Rldi9udWxsIHwgdHIgJyAnICdcbicgfCBzZWQgLW4gLUUgJ3MvXihbQS1aYS16X11bQS1aYS16MC05X10qKT0uKi9VTklUVkFSICciJHUiJyBcMS9wJwpkb25lCmVjaG8gIkVOREUiCg=='
        $befehl = "echo $b64 | base64 -d | bash"
        $LokaleHashes = @{}
        foreach ($n in $Lokal.Keys) { $LokaleHashes[$n] = @($Lokal[$n] | ForEach-Object { $_.Hash }) }

        foreach ($alias in $Knoten) {
            Write-Host ''
            Write-Host "--- $alias" -ForegroundColor White
            # Regel 21.12.2026: nur Projekt-Config und Projekt-known_hosts; Aliasse außerhalb der Projekt-Config werden nicht verbunden.
            if (-not $ProjektConfigSicher) { Write-Befund 'NICHT AUSGEFÜHRT' ("{0}: Projekt-Config nicht vollständig auswertbar (siehe Teil D), nicht verbunden." -f $alias); continue }
            if ($ProjektAliasse -notcontains $alias) { Write-Befund 'NICHT AUSGEFÜHRT' ("{0}: steht nicht in {1}, nicht verbunden." -f $alias, $ProjektSshConfig); continue }
            $ProjektKnownHosts = Join-Path (Join-Path $ProjektStamm '.ssh') 'known_hosts'
            # Nur Projektdateien: keine globale known_hosts, keine Aktualisierung der known_hosts, keine Standardschlüssel aus dem Profil.
            $cfgArg = @('-F', $ProjektSshConfig, '-o', "UserKnownHostsFile=`"$ProjektKnownHosts`"", '-o', 'GlobalKnownHostsFile=none',
                        '-o', 'StrictHostKeyChecking=yes', '-o', 'UpdateHostKeys=no', '-o', 'CheckHostIP=no', '-o', 'IdentitiesOnly=yes')
            $ids = @(& ssh @cfgArg -G $alias 2>$null | Where-Object { $_ -match '^(identityfile|certificatefile) ' } | ForEach-Object { ($_ -split ' ', 2)[1] })
            $stammVoll = [IO.Path]::GetFullPath($ProjektStamm).TrimEnd('\') + '\'
            $aussen = @($ids | Where-Object {
                $p = ($_ -replace '^~', $HOME) -replace '/', '\'
                try { -not [IO.Path]::GetFullPath($p).StartsWith($stammVoll, [StringComparison]::OrdinalIgnoreCase) } catch { $true }
            })
            if ($ids.Count -eq 0 -or $aussen.Count) { Write-Befund 'NICHT AUSGEFÜHRT' ("{0}: wirksame Schlüsseldateien liegen (auch) außerhalb des Projektordners ({1} von {2}); IdentityFile in der Projekt-Config auf Projektpfade setzen. Nicht verbunden." -f $alias, $aussen.Count, $ids.Count); continue }
            $out = @(& ssh @cfgArg -n -T -o BatchMode=yes -o ConnectTimeout=$TimeoutSek $alias $befehl 2>&1 | ForEach-Object { "$_" })
            if ($LASTEXITCODE -ne 0 -or -not ($out -contains 'ENDE')) {
                $fehler = ($out | Where-Object { $_ -notmatch '^(VAR|ENVFILE|UNIT|UNITVAR|HOST|BENUTZER) ' } | Select-Object -First 2) -join ' | '
                Write-Befund 'FEHLGESCHLAGEN' ("{0}: keine vollständige Antwort (Exit {1}). {2}" -f $alias, $LASTEXITCODE, $fehler)
                continue
            }
            $hostZ = $out | Where-Object { $_ -like 'HOST *' } | Select-Object -First 1
            $benZ  = $out | Where-Object { $_ -like 'BENUTZER *' } | Select-Object -First 1
            Write-Host ("    {0} | {1}" -f $hostZ, $benZ) -ForegroundColor DarkGray
            $units = @($out | Where-Object { $_ -like 'UNIT *' })
            if ($units.Count -eq 0) { Write-Befund 'FEHLT' "${alias}: keine Dienste lana*/carpu*/llama* gefunden."; continue }
            foreach ($u in $units) { Write-Host ("    Dienst: {0}" -f $u.Substring(5)) }

            $knotenVars = @{}
            foreach ($z in ($out | Where-Object { $_ -like 'ENVFILE *' })) {
                $t = $z.Split(' ')
                $st = $t[-1]; $unit = $t[1]; $pfad = ($t[2..($t.Count - 2)] -join ' ')
                $s = if ($st -eq 'OK') { 'OK' } elseif ($st -eq 'UNLESBAR') { 'NICHT AUSGEFÜHRT' } else { 'FEHLT' }
                Write-Befund $s ("{0}: {1} lädt {2} – {3}" -f $alias, $unit, $pfad, $st)
            }
            foreach ($z in ($out | Where-Object { $_ -like 'VAR *' })) {
                $t = $z.Split(' ')
                $knotenVars[$t[-2]] = $t[-1]
            }
            $unitVars = @($out | Where-Object { $_ -like 'UNITVAR *' } | ForEach-Object { $_.Split(' ')[-1] } | Sort-Object -Unique)
            if ($unitVars.Count) { Write-Host ("    Direkt in der Unit gesetzt (Namen): {0}" -f ($unitVars -join ', ')) -ForegroundColor DarkGray }

            $gleich = [System.Collections.Generic.List[string]]::new()
            $abw    = [System.Collections.Generic.List[string]]::new()
            $nurKn  = [System.Collections.Generic.List[string]]::new()
            foreach ($n in ($knotenVars.Keys | Sort-Object)) {
                if (-not $LokaleHashes.ContainsKey($n)) { $nurKn.Add($n) }
                elseif ($LokaleHashes[$n] -contains $knotenVars[$n]) { $gleich.Add($n) }
                else { $abw.Add($n) }
            }
            $knotenVars = $null
            Write-Befund 'GLEICH' ("{0}: {1} Variablen identisch mit ENV-Ordner." -f $alias, $gleich.Count)
            if ($abw.Count)   { Write-Befund 'ABWEICHEND' ("{0}: anderer Wert als im ENV-Ordner: {1}" -f $alias, ($abw -join ', ')) }
            if ($nurKn.Count) { Write-Befund 'NUR KNOTEN' ("{0}: nur auf dem Knoten, nicht im ENV-Ordner: {1}" -f $alias, ($nurKn -join ', ')) }

            # Was aus dem ENV-Ordner fehlt auf dem Knoten? Gruppiert nach lokaler Datei.
            $vorhanden = @($gleich) + @($abw)
            foreach ($d in ($kanonisch | Sort-Object Name)) {
                $namen = @($Lokal.Keys | Where-Object { $Lokal[$_].Datei -contains $d.Name } | Sort-Object)
                $fehlt = @($namen | Where-Object { $_ -notin $vorhanden })
                if ($fehlt.Count -eq 0) { continue }
                $s = if ($fehlt.Count -eq $namen.Count) { 'FEHLT' } else { 'TEILWEISE' }
                Write-Befund $s ("{0}: {1} – {2} von {3} fehlen: {4}" -f $alias, $d.Name, $fehlt.Count, $namen.Count, (($fehlt | ForEach-Object { Hide-Geheimnis $_ }) -join ', '))
            }
        }
    }
}

# =====================================================================================
# Zusammenfassung
# =====================================================================================
Write-Abschnitt 'ZUSAMMENFASSUNG'
foreach ($k in $Script:Zaehler.Keys) { Write-Host ('  {0,-17} {1}' -f $k, $Script:Zaehler[$k]) }
Write-Host ''
Write-Host 'Bereitstellung (Übertragung auf Knoten oder Worker) ist R3 und braucht je Ziel eine Einzelfreigabe:' -ForegroundColor White
Write-Host '  1. WIDERSPRUCH-Variablen entscheiden (welcher Wert gilt).'
Write-Host '  2. Variablen nur aus Alt-/Sammeldateien: in die passende Anbieter-.env übernehmen oder verwerfen.'
Write-Host '  3. Ziel je Knoten benennen (Datei und Rechte, z. B. nur für den Dienstbenutzer lesbar).'
Write-Host '  4. Dann DryRun mit Diff (Namen), Freigabe, Übertragung, Readback per Prüfsumme.'
Write-Host ''
Write-Host 'Geändert: nichts | Geprüft: ENV-Ordner (zusammengefasst), Exposition, Worker-Secret-Namen (20.12.), SSH-Aliasse, Knoten (sofern angegeben)' -ForegroundColor DarkGray
Write-Host 'status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false | secrets_transferred=false' -ForegroundColor Green

# Remote-Befehl im Klartext (wird nur lesend auf dem Knoten ausgeführt):
# echo "HOST $(hostnamectl --static 2>/dev/null || hostname)"
# echo "BENUTZER $(id -un)"
# hashe() {
#   f="$1"
#   while IFS= read -r l || [ -n "$l" ]; do
#     l=${l#$'\xef\xbb\xbf'}; l=${l%$'\r'}
#     l2=$(printf '%s' "$l" | sed -E 's/^[[:space:]]*(export[[:space:]]+)?//')
#     printf '%s' "$l2" | grep -Eq '^[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=' || continue
#     n=$(printf '%s' "$l2" | sed -E 's/^([A-Za-z_][A-Za-z0-9_]*).*/\1/')
#     v=$(printf '%s' "$l2" | sed -E 's/^[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=[[:space:]]*//; s/[[:space:]]+$//')
#     case "$v" in \"*\") v=${v#\"}; v=${v%\"};; \'*\') v=${v#\'}; v=${v%\'};; esac
#     if [ -z "$v" ]; then h=LEER; else h=$(printf '%s' "$v" | sha256sum | cut -c1-64); fi
#     echo "VAR $f $n $h"
#   done < "$f"
# }
# pruefe() {
#   u="$1"; f="$2"
#   if [ ! -e "$f" ]; then echo "ENVFILE $u $f FEHLT"; return; fi
#   if [ ! -r "$f" ]; then echo "ENVFILE $u $f UNLESBAR"; return; fi
#   echo "ENVFILE $u $f OK"
#   hashe "$f"
# }
# for u in $(systemctl list-units --type=service --all --no-legend --plain 'lana*' 'carpu*' 'llama*' 2>/dev/null | awk '{print $1}'); do
#   echo "UNIT $u $(systemctl is-active "$u" 2>/dev/null)"
#   systemctl show "$u" -p EnvironmentFiles --value 2>/dev/null | sed -E 's/ \(ignore_errors=.*\)$//' | while IFS= read -r f; do
#     [ -n "$f" ] && pruefe "$u" "$f"
#   done
#   wd=$(systemctl show "$u" -p WorkingDirectory --value 2>/dev/null)
#   if [ -n "$wd" ] && [ -e "$wd/.env" ]; then pruefe "$u" "$wd/.env"; fi
#   systemctl show "$u" -p Environment --value 2>/dev/null | tr ' ' '\n' | sed -n -E 's/^([A-Za-z_][A-Za-z0-9_]*)=.*/UNITVAR '"$u"' \1/p'
# done
# echo "ENDE"
