#Requires -Version 7
<#
.SYNOPSIS
    Lana KI – ENV-Bereitstellung prüfen (nur lesend, R0): Was liegt im ENV-Ordner, und was davon
    steht Lana KI tatsächlich zur Verfügung?

.DESCRIPTION
    Entscheidung Thomas, 20.12.2026: "Der ENV-Ordner muss vollständig Lana KI zur Verfügung stehen."
    Dieses Skript ist der Audit- und DryRun-Schritt dazu. Es schreibt nichts und überträgt nichts.

    Teil A  ENV-Ordner auf diesem PC: kanonische Dateien (env\*.env), Sammel-, Alt- und Backup-
            Dateien, doppelte Variablen und Widersprüche zwischen Dateien.
    Teil B  Cloudflare-Worker-Secrets (Namen, Readback vom 20.12.2026 aus der Cloud-Sitzung)
            gegen die Variablennamen im ENV-Ordner.
    Teil C  Linux-Knoten per SSH (BatchMode): welche ENV-Dateien die Dienste lana*, carpu*, llama*
            laden, und ob deren Variablen mit dem ENV-Ordner übereinstimmen.

    Werte werden nie ausgegeben. Für den Vergleich wird je Wert ein SHA-256 gebildet (lokal und auf
    dem Knoten); die Prüfsummen bleiben im Arbeitsspeicher und werden ebenfalls nicht ausgegeben.
    Ausgegeben werden nur Datei- und Variablennamen, Anzahlen und Vergleichsergebnisse.

.PARAMETER ProjektStamm
    Standard: C:\Carpuncle Cloud\Lana KI

.PARAMETER Knoten
    SSH-Aliasse der zu prüfenden Knoten. Standard: carpuncle-cloud, carpuncle-server, carpuncle-vps

.PARAMETER OhneSsh
    Überspringt Teil C.

.PARAMETER TimeoutSek
    Zeitlimit für den SSH-Verbindungsaufbau (3–60). Standard 10.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaEnvBereitstellung-20261220.ps1"
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string]$ProjektStamm = 'C:\Carpuncle Cloud\Lana KI',
    [string[]]$Knoten = @('carpuncle-cloud', 'carpuncle-server', 'carpuncle-vps'),
    [switch]$OhneSsh,
    [ValidateRange(3, 60)][int]$TimeoutSek = 10
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Script:Zaehler = [ordered]@{}
# '-Knoten a,b' kommt bei pwsh -File als ein Text an: an Kommas aufteilen.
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
    # Datei- oder Variablennamen, die selbst wie ein Schlüssel aussehen, maskieren.
    # Übliche Variablennamen (GROSS_MIT_UNTERSTRICH) bleiben lesbar.
    return [regex]::Replace($Name, '[A-Za-z0-9_\-]{28,}', { param($m) if ($m.Value -cmatch '^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$') { $m.Value } else { 'xxxxxx…[REDACTED, Länge ' + $m.Value.Length + ']' } })
}

function Get-WertHash([string]$Wert) {
    if ([string]::IsNullOrEmpty($Wert)) { return 'LEER' }
    $b = [Text.Encoding]::UTF8.GetBytes($Wert)
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($b)).ToLowerInvariant()
}

function Read-EnvDatei([string]$Pfad) {
    # Liefert je KEY=VALUE-Zeile Name und Wert-Prüfsumme. Werte verlassen diese Funktion nicht.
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

Write-Host ''
Write-Host 'Lana KI – ENV-Bereitstellung prüfen (R0, nur lesend, schreibt und überträgt nichts)' -ForegroundColor Cyan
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

# Variable -> Liste der Fundstellen in kanonischen Dateien
$Lokal = @{}
Write-Host ''
Write-Host 'Kanonische Laufzeitquellen (env\<anbieter>.env):' -ForegroundColor White
Write-Host ('  {0,-32} {1,9} {2,6}  {3}' -f 'Datei', 'Variablen', 'leer', 'geändert') -ForegroundColor DarkGray
foreach ($d in ($kanonisch | Sort-Object Name)) {
    $vars = Read-EnvDatei $d.FullName
    $leer = @($vars | Where-Object { $_.Hash -eq 'LEER' }).Count
    Write-Host ('  {0,-32} {1,9} {2,6}  {3:yyyy-MM-dd HH:mm}' -f (Hide-Geheimnis $d.Name), $vars.Count, $leer, $d.LastWriteTime)
    foreach ($v in $vars) {
        if (-not $Lokal.ContainsKey($v.Name)) { $Lokal[$v.Name] = [System.Collections.Generic.List[object]]::new() }
        $Lokal[$v.Name].Add([pscustomobject]@{ Datei = $d.Name; Hash = $v.Hash })
    }
}
Write-Befund 'NUR LESEN' ("{0} kanonische Dateien, {1} verschiedene Variablennamen." -f $kanonisch.Count, $Lokal.Count)

# Doppelte Variablen und Widersprüche zwischen kanonischen Dateien
foreach ($name in ($Lokal.Keys | Sort-Object)) {
    $f = $Lokal[$name]
    if ($f.Count -lt 2) { continue }
    $dateien = ($f | ForEach-Object { $_.Datei } | Sort-Object -Unique) -join ', '
    $werte = @($f | Where-Object { $_.Hash -ne 'LEER' } | ForEach-Object { $_.Hash } | Sort-Object -Unique)
    if ($werte.Count -gt 1) {
        Write-Befund 'WIDERSPRUCH' ("{0}: {1} verschiedene Werte in {2}. Welcher gilt, muss entschieden werden." -f (Hide-Geheimnis $name), $werte.Count, $dateien)
    } else {
        Write-Befund 'DOPPELT' ("{0}: mehrfach definiert ({1}), Werte gleich." -f (Hide-Geheimnis $name), $dateien)
    }
}

# Sonderregel TokenPlus
if ($Lokal.ContainsKey('TOKENPLUS_MANAGEMENT_API_KEY')) {
    Write-Befund 'HINWEIS' 'TOKENPLUS_MANAGEMENT_API_KEY: Verwaltungsschlüssel – nur für einen Verwaltungsadapter bereitstellen, nie als Modellschlüssel.'
}

# Sammel-, Alt-, Backup- und Unterordner-Dateien
Write-Host ''
Write-Host 'Weitere Dateien im ENV-Ordner (keine kanonische Laufzeitquelle):' -ForegroundColor White
$NurAlt = @{}
foreach ($d in ($sonstige | Sort-Object FullName)) {
    $rel = [IO.Path]::GetRelativePath($EnvPfad, $d.FullName)
    $anzeige = Hide-Geheimnis $rel
    $binaer = $d.Extension -in @('.docx', '.doc', '.pdf', '.zip', '.7z', '.xlsx', '.png', '.jpg', '.kdbx', '.pfx', '.p12')
    if ($binaer -or $d.Length -gt 2MB) {
        Write-Befund 'SECRET_RISK' ("{0}  ({1:N0} Byte, {2:yyyy-MM-dd HH:mm}) – nicht ausgewertet (Binär oder > 2 MB)." -f $anzeige, $d.Length, $d.LastWriteTime)
        continue
    }
    $vars = Read-EnvDatei $d.FullName
    $gleich = 0; $abw = 0; $nurHier = [System.Collections.Generic.List[string]]::new()
    foreach ($v in $vars) {
        if ($Lokal.ContainsKey($v.Name)) {
            $hs = @($Lokal[$v.Name] | ForEach-Object { $_.Hash })
            if ($hs -contains $v.Hash) { $gleich++ } else { $abw++ }
        } else {
            if (-not $nurHier.Contains($v.Name)) { $nurHier.Add($v.Name) }
            if (-not $NurAlt.ContainsKey($v.Name)) { $NurAlt[$v.Name] = [System.Collections.Generic.List[string]]::new() }
            if (-not $NurAlt[$v.Name].Contains($anzeige)) { $NurAlt[$v.Name].Add($anzeige) }
        }
    }
    Write-Befund 'SECRET_RISK' ("{0}  ({1:yyyy-MM-dd HH:mm}) – {2} Variablen: {3} gleich wie kanonisch, {4} abweichend, {5} nur hier." -f $anzeige, $d.LastWriteTime, $vars.Count, $gleich, $abw, $nurHier.Count)
}
if ($NurAlt.Count -gt 0) {
    Write-Host ''
    Write-Host 'Variablen, die NUR in Sammel-/Alt-/Backup-Dateien stehen (gingen bei reiner Bereitstellung der kanonischen Dateien verloren):' -ForegroundColor White
    foreach ($n in ($NurAlt.Keys | Sort-Object)) {
        Write-Befund 'FEHLT' ("{0}  ← {1}" -f (Hide-Geheimnis $n), ($NurAlt[$n] -join ', '))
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
} else {
    Write-Abschnitt 'TEIL C – Linux-Knoten (ssh BatchMode, nur lesend: Dienste, EnvironmentFiles, Variablenabgleich)'
    $ssh = Get-Command ssh -ErrorAction SilentlyContinue
    if (-not $ssh) {
        Write-Befund 'NICHT AUSGEFÜHRT' 'ssh nicht gefunden.'
    } else {
        $cfgArg = @()
        $sshConfig = Join-Path (Join-Path $ProjektStamm '.ssh') 'config'
        if (Test-Path -LiteralPath $sshConfig -PathType Leaf) { $cfgArg = @('-F', $sshConfig) }
        # Remote-Befehl (Klartext: siehe Kommentar am Dateiende), Base64 gegen Quoting-Probleme.
        $b64 = 'ZWNobyAiSE9TVCAkKGhvc3RuYW1lY3RsIC0tc3RhdGljIDI+L2Rldi9udWxsIHx8IGhvc3RuYW1lKSIKZWNobyAiQkVOVVRaRVIgJChpZCAtdW4pIgpoYXNoZSgpIHsKICBmPSIkMSIKICB3aGlsZSBJRlM9IHJlYWQgLXIgbCB8fCBbIC1uICIkbCIgXTsgZG8KICAgIGw9JHtsIyQnXHhlZlx4YmJceGJmJ307IGw9JHtsJSQnXHInfQogICAgbDI9JChwcmludGYgJyVzJyAiJGwiIHwgc2VkIC1FICdzL15bWzpzcGFjZTpdXSooZXhwb3J0W1s6c3BhY2U6XV0rKT8vLycpCiAgICBwcmludGYgJyVzJyAiJGwyIiB8IGdyZXAgLUVxICdeW0EtWmEtel9dW0EtWmEtejAtOV9dKltbOnNwYWNlOl1dKj0nIHx8IGNvbnRpbnVlCiAgICBuPSQocHJpbnRmICclcycgIiRsMiIgfCBzZWQgLUUgJ3MvXihbQS1aYS16X11bQS1aYS16MC05X10qKS4qL1wxLycpCiAgICB2PSQocHJpbnRmICclcycgIiRsMiIgfCBzZWQgLUUgJ3MvXltBLVphLXpfXVtBLVphLXowLTlfXSpbWzpzcGFjZTpdXSo9W1s6c3BhY2U6XV0qLy87IHMvW1s6c3BhY2U6XV0rJC8vJykKICAgIGNhc2UgIiR2IiBpbiBcIipcIikgdj0ke3YjXCJ9OyB2PSR7diVcIn07OyBcJypcJykgdj0ke3YjXCd9OyB2PSR7diVcJ307OyBlc2FjCiAgICBpZiBbIC16ICIkdiIgXTsgdGhlbiBoPUxFRVI7IGVsc2UgaD0kKHByaW50ZiAnJXMnICIkdiIgfCBzaGEyNTZzdW0gfCBjdXQgLWMxLTY0KTsgZmkKICAgIGVjaG8gIlZBUiAkZiAkbiAkaCIKICBkb25lIDwgIiRmIgp9CnBydWVmZSgpIHsKICB1PSIkMSI7IGY9IiQyIgogIGlmIFsgISAtZSAiJGYiIF07IHRoZW4gZWNobyAiRU5WRklMRSAkdSAkZiBGRUhMVCI7IHJldHVybjsgZmkKICBpZiBbICEgLXIgIiRmIiBdOyB0aGVuIGVjaG8gIkVOVkZJTEUgJHUgJGYgVU5MRVNCQVIiOyByZXR1cm47IGZpCiAgZWNobyAiRU5WRklMRSAkdSAkZiBPSyIKICBoYXNoZSAiJGYiCn0KZm9yIHUgaW4gJChzeXN0ZW1jdGwgbGlzdC11bml0cyAtLXR5cGU9c2VydmljZSAtLWFsbCAtLW5vLWxlZ2VuZCAtLXBsYWluICdsYW5hKicgJ2NhcnB1KicgJ2xsYW1hKicgMj4vZGV2L251bGwgfCBhd2sgJ3twcmludCAkMX0nKTsgZG8KICBlY2hvICJVTklUICR1ICQoc3lzdGVtY3RsIGlzLWFjdGl2ZSAiJHUiIDI+L2Rldi9udWxsKSIKICBzeXN0ZW1jdGwgc2hvdyAiJHUiIC1wIEVudmlyb25tZW50RmlsZXMgLS12YWx1ZSAyPi9kZXYvbnVsbCB8IHNlZCAtRSAncy8gXChpZ25vcmVfZXJyb3JzPS4qXCkkLy8nIHwgd2hpbGUgSUZTPSByZWFkIC1yIGY7IGRvCiAgICBbIC1uICIkZiIgXSAmJiBwcnVlZmUgIiR1IiAiJGYiCiAgZG9uZQogIHdkPSQoc3lzdGVtY3RsIHNob3cgIiR1IiAtcCBXb3JraW5nRGlyZWN0b3J5IC0tdmFsdWUgMj4vZGV2L251bGwpCiAgaWYgWyAtbiAiJHdkIiBdICYmIFsgLWUgIiR3ZC8uZW52IiBdOyB0aGVuIHBydWVmZSAiJHUiICIkd2QvLmVudiI7IGZpCiAgc3lzdGVtY3RsIHNob3cgIiR1IiAtcCBFbnZpcm9ubWVudCAtLXZhbHVlIDI+L2Rldi9udWxsIHwgdHIgJyAnICdcbicgfCBzZWQgLW4gLUUgJ3MvXihbQS1aYS16X11bQS1aYS16MC05X10qKT0uKi9VTklUVkFSICciJHUiJyBcMS9wJwpkb25lCmVjaG8gIkVOREUiCg=='
        $befehl = "echo $b64 | base64 -d | bash"
        $LokaleHashes = @{}
        foreach ($n in $Lokal.Keys) { $LokaleHashes[$n] = @($Lokal[$n] | ForEach-Object { $_.Hash }) }

        foreach ($alias in $Knoten) {
            Write-Host ''
            Write-Host "--- $alias" -ForegroundColor White
            $out = @(& ssh @cfgArg -n -T -o BatchMode=yes -o ConnectTimeout=$TimeoutSek -o StrictHostKeyChecking=yes $alias $befehl 2>&1 | ForEach-Object { "$_" })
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
Write-Host 'Geändert: nichts | Geprüft: ENV-Ordner, Worker-Secret-Namen (20.12.), Knoten per SSH (sofern nicht übersprungen)' -ForegroundColor DarkGray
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
