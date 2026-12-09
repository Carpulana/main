#Requires -Version 7
<#
.SYNOPSIS
    Lana KI × Carpuncle Cloud × KI Game – Quellen- und Ist-Stand-Abgleich vom 08.12.2026 (nur lesend, R0).

.DESCRIPTION
    Teil 1 (eingebettet, ohne Netz): Ergebnis der Sichtung aller 13 Quellen (10 Uploads, 3 Repo-Dateien)
    und Abgleich mit dem Cloudflare-Live-Readback vom 08.12.2026 (Konto-Inventar über die
    Cloudflare-API, nur GET bzw. SELECT; durchgeführt von Claude in der Cloud-Sitzung).

    Teil 2 (auf diesem PC, nur lesend): prüft die Punkte, die aus der Cloud-Sitzung nicht messbar
    waren – Projektstamm, kanonische Projektdateien, Master-State-Revision, ENV-Ordner (nur
    Dateinamen und Variablennamen), .ssh-Ordner, öffentliche Endpunkte und – per SSH im BatchMode –
    Hostname, Dienste und Ports der vier Linux-Knoten.

    Das Skript schreibt nichts: keine Datei, kein Log, keine Registry, keine Änderung an Servern.
    Es gibt deshalb keinen -Apply-Pfad. ENV-Werte, Schlüssel und Tokens werden nie ausgegeben.
    Wer eine Ablage möchte:  ... | Tee-Object  bewusst selbst anhängen.

.PARAMETER ProjektStamm
    Kanonischer Projektstamm. Standard: C:\Carpuncle Cloud\Lana KI

.PARAMETER ToolsPfad
    Kanonischer Tools-Pfad. Standard: C:\Carpuncle Cloud\Tools

.PARAMETER OhneNetz
    Überspringt die HTTP-Prüfung der öffentlichen Endpunkte.

.PARAMETER OhneSsh
    Überspringt die lesende SSH-Abfrage der Linux-Knoten.

.PARAMETER TimeoutSek
    Zeitlimit je HTTP-Abfrage und SSH-Verbindungsaufbau in Sekunden (3–60). Standard 10.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaQuellenAbgleich-20261208.ps1"

.EXAMPLE
    pwsh -NoProfile -File ".\Get-LanaQuellenAbgleich-20261208.ps1" -OhneSsh
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string]$ProjektStamm = 'C:\Carpuncle Cloud\Lana KI',
    [ValidateNotNullOrEmpty()][string]$ToolsPfad    = 'C:\Carpuncle Cloud\Tools',
    [switch]$OhneNetz,
    [switch]$OhneSsh,
    [ValidateRange(3, 60)][int]$TimeoutSek = 10
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Script:Ergebnisse = [System.Collections.Generic.List[object]]::new()

function Write-Abschnitt([string]$Titel) {
    Write-Host ''
    Write-Host ('=' * 100) -ForegroundColor DarkGray
    Write-Host "  $Titel" -ForegroundColor Cyan
    Write-Host ('=' * 100) -ForegroundColor DarkGray
}

function Get-StatusFarbe([string]$Status) {
    switch -Regex ($Status) {
        '^(PASS|OK|LIVE_VERIFIED)$'                  { 'Green' }
        '^(FAIL|FEHLGESCHLAGEN|SECRET_RISK)$'         { 'Red' }
        '^(CONFLICT|WIDERSPRUCH|FRIST|RISIKO)$'       { 'Magenta' }
        '^(NEEDS_TEST|NOT_RUN|BLOCKED|NICHT_GEFUNDEN|NOT_IMPLEMENTED)$' { 'Yellow' }
        default                                       { 'Gray' }
    }
}

function Write-Befund {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][string]$Text,
        [string]$Bereich = 'Lokal',
        [switch]$NichtZaehlen
    )
    Write-Host ('{0,-8} ' -f $Id) -NoNewline -ForegroundColor White
    Write-Host ('{0,-16} ' -f $Status) -NoNewline -ForegroundColor (Get-StatusFarbe $Status)
    Write-Host $Text
    if (-not $NichtZaehlen) {
        $Script:Ergebnisse.Add([pscustomobject]@{ Id = $Id; Bereich = $Bereich; Status = $Status; Text = $Text })
    }
}

function Hide-Geheimnis([string]$Name) {
    # Dateinamen können Secrets enthalten (Befund 21.11.2026: OAuth-Client-Secret im Dateinamen).
    if ($Name -match '[A-Za-z0-9_\-]{28,}') {
        $kurz = if ($Name.Length -gt 6) { $Name.Substring(0, 6) } else { $Name }
        return "$kurz…[REDACTED, Länge $($Name.Length)]"
    }
    return $Name
}

# ---------------------------------------------------------------------------------------------
# TEIL 1 – Ergebnis der Sichtung (eingebettet, Stand 08.12.2026)
# ---------------------------------------------------------------------------------------------

Write-Host ''
Write-Host 'Lana KI – Quellen- und Ist-Stand-Abgleich 08.12.2026  (R0, nur lesend, schreibt nichts)' -ForegroundColor Cyan
Write-Host ("Lauf: {0:yyyy-MM-dd HH:mm:ss}  Rechner: {1}  PowerShell {2}" -f (Get-Date), [Environment]::MachineName, $PSVersionTable.PSVersion)

Write-Abschnitt 'TEIL 1a – Quelleninventar und Rangfolge (gesichtet am 08.12.2026)'

$Quellen = @(
    [pscustomobject]@{ Nr='Q01'; Datei='lana_ki_handbuch.docx';                              Stand='14.–21.11.2026'; Bewertung='JÜNGSTE Projektquelle. Memory-Endplan + Nachtrag 21.11. mit USER_SPECIFIED-Entscheidungen (D1 führend, SSH-Rücktunnel erlaubt, Domain je Server).' }
    [pscustomobject]@{ Nr='Q02'; Datei='Gesamtplan Lana KI + ki_game (Grok Bot).pdf';        Stand='30.11.2026';     Bewertung='Plan R1–R6 + R0-Bestand 30.11. (DOCUMENTED, von Claude gemessen). Bild-PDF ohne Text.' }
    [pscustomobject]@{ Nr='Q03'; Datei='KI-Freundinnen-Gruppe in Lana KI (Grok Bot).pdf';   Stand='29.11.2026';     Bewertung='PROPOSAL/UNVERIFIED, keine Work-ID. Gruppen-/Gedächtnisentwurf fürs Spiel. Bild-PDF.' }
    [pscustomobject]@{ Nr='Q04'; Datei='Lana-KI-Handbuch.pdf';                               Stand='14.–18.11.2026'; Bewertung='Statuskapitel 14.11., Lückenliste L-01…L-29, Health-Bericht 18.11. Enthält IPs/Tenant-IDs → nur intern.' }
    [pscustomobject]@{ Nr='Q05'; Datei='Lana-KI-Handbuch_1.docx';                            Stand='17.11.2026';     Bewertung='Ältere Word-Fassung von Q04 (≈70 % in Q04 enthalten). Ersetzt durch Q04.' }
    [pscustomobject]@{ Nr='Q06'; Datei='produkt.docx';                                       Stand='15.11.2026';     Bewertung='P0-Startplan: Erststart über Workers AI. Modellweg widerspricht Q02 (llama-server/Qwen3) → L-22.' }
    [pscustomobject]@{ Nr='Q07'; Datei='2026_11_13_…Gesamthandbuch_erweitert.pdf';           Stand='bis 14.11.2026'; Bewertung='457 S., textidentisch mit Q08 (nur Binärdatei verschieden) → DUBLETTE. HISTORICAL.' }
    [pscustomobject]@{ Nr='Q08'; Datei='handbuch.pdf';                                       Stand='bis 14.11.2026'; Bewertung='DUBLETTE von Q07. HISTORICAL.' }
    [pscustomobject]@{ Nr='Q09'; Datei='handbuch.docx';                                      Stand='14.11.2026';     Bewertung='Word-Quelle des Gesamthandbuchs (≈60 % Satzüberdeckung mit Q07/Q08, Rest Formatierung). HISTORICAL.' }
    [pscustomobject]@{ Nr='Q10'; Datei='KI-Girlfriend-Spiel-Status1.docx';                   Stand='01.08.2026';     Bewertung='Vision Spiel, alle Phasen "offen". HISTORICAL, durch Q02/Q03 überholt.' }
    [pscustomobject]@{ Nr='Q11'; Datei='Repo: CLAUDE.md';                                    Stand='Dez. 2026';      Bewertung='Referenz für Cloud-Sitzungen. Enthält "kein ssh -R" → WIDERSPRUCH zu Q01 (21.11.).' }
    [pscustomobject]@{ Nr='Q12'; Datei='Repo: Anweisungen.md';                               Stand='06.12.2026';     Bewertung='Zusammenführung inkl. W1–W5. W5 ("7 Tabellen") live widerlegt.' }
    [pscustomobject]@{ Nr='Q13'; Datei='Repo: README.md';                                    Stand='–';              Bewertung='Leer ("# main"). Ohne Aussagewert.' }
)
foreach ($q in $Quellen) {
    Write-Host ('{0,-4} {1,-50} {2,-15} ' -f $q.Nr, $q.Datei, $q.Stand) -NoNewline -ForegroundColor White
    Write-Host $q.Bewertung
}
Write-Host ''
Write-Host 'Nicht in dieser Sichtung verfügbar (nur auf dem PC): Systemanweisungen.md, MEMORY.md, AGENTS.md,' -ForegroundColor Yellow
Write-Host 'ARBEITSREGELN.md, Bot-Anweisungen-Programmierung.md, Lana-Auftragsregister-2026-12-08.md,' -ForegroundColor Yellow
Write-Host 'Lana-KI-Auftragsregister-Fassung-2.md, UEBERGABE-20261205-zusammengefuehrt.md, project-memory.md,' -ForegroundColor Yellow
Write-Host 'lana-master-state.json → Existenz wird in Teil 2 geprüft; Inhalt/Register-Abgleich LA-001…LA-261: BLOCKED.' -ForegroundColor Yellow

Write-Abschnitt 'TEIL 1b – Doku gegen Cloudflare-Live-Readback 08.12.2026 (Konto-Inventar, nur GET/SELECT)'

$LiveBefunde = @(
    ,@('C01','LIVE_VERIFIED','Zonen: 6 aktiv, alle Free (carpu.eu, carpuncle.de, carpuncle.eu, carpu.org, lana-ki.app, lana-ki.de). Q04 (14.11.) nannte 5 → HISTORICAL; Q02 (30.11.) stimmt.')
    ,@('C02','CONFLICT',     'Worker: 9 statt 8 (Q02). Neu, undokumentiert: lana-ki-landing-en-test (geändert 07.12.). lana-ki-mcp-proxy zuletzt geändert 01.12. (nach Q02).')
    ,@('C03','LIVE_VERIFIED','Worker-Domains: gateway.lana-ki.de → ai-gateway-proxy, memory.lana-ki.de → lana-memory. Routen: alle 6 Apex-Domains → lana-ki-landing; auth.lana-ki.de/* → lana-ki-auth.')
    ,@('C04','NEEDS_TEST',   'Route memory.gateway.lana-ki.de/* → lana-memory mit eigenem DNS-Eintrag (proxied) – in keiner Quelle dokumentiert, vermutlich Fehlroute. Nur prüfen, nicht entfernen (R3).')
    ,@('C05','LIVE_VERIFIED','D1 lana-memory: 6 Tabellen – facts 242, decisions 13, events 2, claims 2, meta 1, character_memory 0. Listen-API meldet weiter num_tables=0 (Anzeigefehler bestätigt).')
    ,@('C06','CONFLICT',     'Q12/W5 nennt 7 Tabellen → live 6. Q01 (21.11.): 194 facts/12 decisions/2 events → seitdem +48 facts, +1 decision. W4: character_memory existiert, ist aber leer.')
    ,@('C07','CONFLICT',     'Cloudflare Tunnel: 2 aktiv/healthy, je 4 Verbindungen (Frankfurt). lana-pixel-ssh (angelegt 24.11., pixel-ssh.carpuncle.eu) und lana-cloud (angelegt 30.11., app.carpu.eu). Beide NACH Entscheidung 13.11. "keine Cloudflare Tunnel"; Q01 21.11. bestätigt Verbot wörtlich für Cloudflare Tunnel. Q02 kennt lana-cloud nicht. Nicht anfassen; Entscheidung nötig.')
    ,@('C08','RISIKO',       'AI Gateway lana-ai-gateway: authentication=false, Logs an. Offener Punkt aus Q01 (21.11.) unverändert – fremde Aufrufer können den Weg nutzen.')
    ,@('C09','LIVE_VERIFIED','Access: 9 Apps. "Lana" (gateway.lana-ki.de/mcp) ist nur Lesezeichen und schützt nichts (Q02-P1 bestätigt). docs.lana-ki.de → 302 auf Access-Login (PASS: Handbuch geschützt).')
    ,@('C10','PASS',         'lana-ki.de liefert 200, 4.419 B, Titel "Lana KI · Carpuncle Cloud" – das 13–17-MB-Handbuch ist auf der Startseite nicht mehr öffentlich (Q01 33.1 umgesetzt, nur Startseite geprüft).')
    ,@('C11','NOT_IMPLEMENTED','carpu.eu liefert die Landing-Seite "carpuncle-vps · Carpuncle Cloud" über den Worker lana-ki-landing (nicht vom VPS selbst, Q02 ungenau). Spiel-App auf carpu.eu: nicht veröffentlicht.')
    ,@('C12','LIVE_VERIFIED','Pages: nur lana-docs (docs.lana-ki.de). Keine Pages-Apps für lana-ki.de/carpu.eu (Q02 R4: NOT_RUN).')
    ,@('C13','LIVE_VERIFIED','R2: lana-assets, lana-exports, lana-knowledge. KV: lana-ai-router-usage, LANA_CONTROL_AUDIT, lana-mcp-queue, ISSUED_TOKENS. In Q01–Q04 nicht inventarisiert → Doku nachziehen.')
    ,@('C14','RISIKO',       'Öffentliche DNS-only-A/AAAA-Einträge veröffentlichen Server-Adressen (cloud/server/vps.lana-ki.de, *.carpuncle.de, host.*, ssh.*, carpuncle-*.carpu.eu). Q02: Entfernen erst nach R3-Abnahme.')
    ,@('C15','NEEDS_TEST',   'auth.lana-ki.de: TLS-Handshake jetzt erfolgreich (Q01 21.11.: TLS-Fehler) → Wurzel liefert 404. OAuth-Funktion ungetestet.')
    ,@('C16','NOT_RUN',      'gateway.lana-ki.de/mcp aus der Cloud-Sitzung nicht messbar (Proxy der Sitzung meldete 502 "injection failed" – kein Befund über das Gateway). Wird in Teil 2 von hier geprüft.')
    ,@('C17','NEEDS_TEST',   'carpuncle.de: 403 Cloudflare-Challenge ("Just a moment") für automatisierte Abfrage – Bot-Schutz aktiv; Browserprüfung offen.')
    ,@('C18','FRIST',        'Azure-Startguthaben 200 USD verfällt HEUTE 08.12.2026 (Q01 33.2, Q04 L-27). Laptop-Zeitgeber sollte gpt-5-mini-Deployment am 07.12., 12:00 löschen – Ausführung UNVERIFIED. Ohne Azure-Zugang hier nicht prüfbar.')
)
foreach ($b in $LiveBefunde) { Write-Befund -Id $b[0] -Status $b[1] -Text $b[2] -Bereich 'Cloudflare-Live' }

Write-Abschnitt 'TEIL 1c – Offene Widersprüche zwischen den Quellen (nicht eigenmächtig aufgelöst)'

$Konflikte = @(
    ,@('K01','WIDERSPRUCH','Tunnel/SSH: Repo-CLAUDE.md "kein ssh -R" ↔ Q01 21.11. (USER_SPECIFIED) "SSH-Rücktunnel erlaubt, Verbot gilt wörtlich Cloudflare Tunnel" ↔ live 2 Cloudflare Tunnel (C07). Wirkung: Repo-Regel ist veraltet, Tunnel-Bestand verstößt gegen die Regel.')
    ,@('K02','WIDERSPRUCH','Spielbasis: CLAUDE.md/Anweisungen "Aria, Nova, vorhandene SQLite-Daten konsolidieren" ↔ Q02 30.11. "Verworfen: feste Figuren Aria/Nova/…, alte Datenbanken; 0 Seed-Figuren, neues D1-Schema". Wirkung: Grundlage für V0.1 unklar.')
    ,@('K03','WIDERSPRUCH','Spielspeicher: carpu-world SQLite auf carpuncle-server (V0.1-Empfehlung Q02) ↔ Durable Object + D1 + R2 (Zielbild Q02/Q03). Q02: "UNGEKLÄRT, bis du entscheidest".')
    ,@('K04','WIDERSPRUCH','Modellweg: llama-server Qwen3 je Server (Q02, Q04) ↔ Workers AI als P0-Erststart (Q06) ↔ Azure gpt-5-mini (Q01). Q02/Q03: Workers AI, Azure, Gemini für Adult-Inhalte ausgeschlossen. L-22 offen.')
    ,@('K05','WIDERSPRUCH','Memory-Quelle: Q01 Kap. 1/18 config\memory\current.json ↔ Q01 33.1 (21.11., USER_SPECIFIED) D1 führend, master-state/MEMORY.md nur Ansicht. Neuere Nutzerentscheidung gilt; Kap. 18/25/26 nicht mehr ausführen.')
    ,@('K06','CONFLICT',   'Master-State-Revision: 17 (GitHub-Spiegel), 47, 48/49, 51, 54, 58 (15.11.), 87 (MEMORY Rev 87, Q02). Nur lokaler Readback entscheidet → Teil 2.')
    ,@('K07','WIDERSPRUCH','Lana-Kern: Q01 21.11. "Lana Core läuft auf keinem Knoten" ↔ Q02 30.11. "lana-ki.service v0.2.0 läuft auf cloud/server/vps, /health 200". Q02 ist jünger, aber DOCUMENTED → Teil 2 (SSH).')
    ,@('K08','WIDERSPRUCH','Hardware carpuncle-cloud: 12 Threads/24 GB (Q04, 14.11.) ↔ 16 Kerne/32,1 GB (Q02, 30.11., nach Neuinstallation 16.11.). → Teil 2 (SSH).')
    ,@('K09','WIDERSPRUCH','Gedächtnistrennung: D1 lana-memory (Projektgedächtnis) enthält Tabelle character_memory (Spielgedächtnis); Q02 verlangt eigene Spiel-D1. Tabelle ist leer (C05) → Risiko gering, Entscheidung offen.')
    ,@('K10','WIDERSPRUCH','Tools-Pfad (W1): C:\Carpuncle Cloud\Tools ↔ zusätzlich C:\Carpuncle Cloud\Lana KI\Tools. → Teil 2.')
    ,@('K11','WIDERSPRUCH','Builds: Q02 "Builds in GitLab CI" ↔ Q03 "GitLab bevorzugt" ↔ Konflikt Claude-Sitzung 23.11. (GitHub-Plugin, Draft-PR). GitHub bleibt nur Referenz.')
)
foreach ($k in $Konflikte) { Write-Befund -Id $k[0] -Status $k[1] -Text $k[2] -Bereich 'Quellen' }

# ---------------------------------------------------------------------------------------------
# TEIL 2 – Lesende Prüfung auf diesem PC
# ---------------------------------------------------------------------------------------------

Write-Abschnitt 'TEIL 2a – Projektstamm, kanonische Dateien, Tools-Pfad'

if (-not (Test-Path -LiteralPath $ProjektStamm -PathType Container)) {
    Write-Befund -Id 'P00' -Status 'FEHLGESCHLAGEN' -Text "Projektstamm nicht gefunden: $ProjektStamm – lokale Prüfungen übersprungen."
    $StammOk = $false
} else {
    Write-Befund -Id 'P00' -Status 'OK' -Text "Projektstamm vorhanden: $ProjektStamm"
    $StammOk = $true
}

$Ausschluss = @('env', '.ssh', '.git', 'node_modules')

if ($StammOk) {
    $Kanonisch = @(
        'AGENTS.md', 'ARBEITSREGELN.md', 'CLAUDE.md', 'MEMORY.md', 'README.md', 'Systemanweisungen.md',
        'Globale-Ablage.html', 'Anweisungen.md', 'Bot-Anweisungen-Programmierung.md',
        'Lana-Auftragsregister-2026-12-08.md', 'Lana-KI-Auftragsregister-Fassung-2.md',
        'UEBERGABE-20261205-zusammengefuehrt.md', 'project-memory.md', 'preferences.md'
    )
    # Einmalige Dateiliste bis Tiefe 3, ohne env/.ssh/.git (keine Inhalte, nur Namen und Metadaten).
    $Alle = Get-ChildItem -LiteralPath $ProjektStamm -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $Ausschluss -notcontains $_.Name } |
        ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -File -Recurse -Depth 2 -Force -ErrorAction SilentlyContinue }
    $Alle = @($Alle) + @(Get-ChildItem -LiteralPath $ProjektStamm -File -Force -ErrorAction SilentlyContinue)

    $i = 0
    foreach ($name in $Kanonisch) {
        $i++
        $treffer = @($Alle | Where-Object { $_.Name -ieq $name })
        $id = 'P{0:D2}' -f $i
        if ($treffer.Count -eq 0) {
            Write-Befund -Id $id -Status 'NICHT_GEFUNDEN' -Text "$name (bis Tiefe 3, ohne env/.ssh)"
        } else {
            foreach ($t in $treffer) {
                $rel = [System.IO.Path]::GetRelativePath($ProjektStamm, $t.FullName)
                $st = if ($treffer.Count -gt 1) { 'CONFLICT' } else { 'OK' }
                Write-Befund -Id $id -Status $st -Text ("{0}  ({1:N0} B, geändert {2:yyyy-MM-dd HH:mm})" -f $rel, $t.Length, $t.LastWriteTime)
            }
        }
    }

    # W1 Tools-Pfad
    $t1 = Test-Path -LiteralPath $ToolsPfad -PathType Container
    $t2 = Test-Path -LiteralPath (Join-Path $ProjektStamm 'Tools') -PathType Container
    $st = if ($t1 -and $t2) { 'CONFLICT' } elseif ($t1) { 'OK' } else { 'NEEDS_TEST' }
    Write-Befund -Id 'P20' -Status $st -Text "K10/W1 Tools-Pfad: '$ToolsPfad' vorhanden=$t1; '$(Join-Path $ProjektStamm 'Tools')' vorhanden=$t2"

    # ENV-Dateien außerhalb von env (konkurrierende ENV-Ablagen)
    $envAussen = @($Alle | Where-Object { $_.Name -like '*.env' -or $_.Name -ieq '.env' })
    if ($envAussen.Count -eq 0) {
        Write-Befund -Id 'P21' -Status 'OK' -Text 'Keine *.env-Dateien außerhalb von env (bis Tiefe 3).'
    } else {
        foreach ($e in $envAussen) {
            $rel = [System.IO.Path]::GetRelativePath($ProjektStamm, $e.DirectoryName)
            Write-Befund -Id 'P21' -Status 'RISIKO' -Text ("ENV-Datei außerhalb von env: {0}\{1}" -f $rel, (Hide-Geheimnis $e.Name))
        }
    }
}

Write-Abschnitt 'TEIL 2b – Master-State (nur Revision und Zeitstempel)'

$MasterPfad = Join-Path $ProjektStamm 'config\lana-master-state.json'
if (-not (Test-Path -LiteralPath $MasterPfad -PathType Leaf)) {
    Write-Befund -Id 'M01' -Status 'NICHT_GEFUNDEN' -Text $MasterPfad
} else {
    $mi = Get-Item -LiteralPath $MasterPfad
    Write-Befund -Id 'M01' -Status 'OK' -Text ("{0} ({1:N0} B, geändert {2:yyyy-MM-dd HH:mm})" -f $MasterPfad, $mi.Length, $mi.LastWriteTime)
    try {
        $json = Get-Content -LiteralPath $MasterPfad -Raw -Encoding utf8 | ConvertFrom-Json -Depth 100
        $kandidaten = [System.Collections.Generic.List[string]]::new()
        function Find-Revision($obj, [string]$pfad, [int]$tiefe) {
            if ($tiefe -gt 2 -or $null -eq $obj -or $obj -isnot [pscustomobject]) { return }
            foreach ($p in $obj.PSObject.Properties) {
                $voll = if ($pfad) { "$pfad.$($p.Name)" } else { $p.Name }
                if ($p.Name -match '^(revision|rev|master_revision|state_revision|version|updated_at|last_updated|updated|stand)$' -and
                    ($p.Value -is [string] -or $p.Value -is [int] -or $p.Value -is [long] -or $p.Value -is [double] -or $p.Value -is [datetime])) {
                    $kandidaten.Add("$voll = $($p.Value)")
                }
                Find-Revision $p.Value $voll ($tiefe + 1)
            }
        }
        Find-Revision $json '' 0
        if ($kandidaten.Count -eq 0) {
            Write-Befund -Id 'M02' -Status 'NEEDS_TEST' -Text ('Keine Revisionsangabe gefunden. Oberste Schlüssel: ' + (($json.PSObject.Properties.Name) -join ', '))
        } else {
            Write-Befund -Id 'M02' -Status 'LIVE_VERIFIED' -Text ('K06 Revision lokal: ' + ($kandidaten -join ' | ') + '  (Doku-Kandidaten: 17, 47, 48/49, 51, 54, 58, 87)')
        }
        $hatCarpuWorld = (Get-Content -LiteralPath $MasterPfad -Raw -Encoding utf8) -match 'carpu-world'
        Write-Befund -Id 'M03' -Status ($(if ($hatCarpuWorld) { 'OK' } else { 'NEEDS_TEST' })) -Text "Eintrag 'carpu-world' im Master vorhanden=$hatCarpuWorld (Q02: fehlte in Rev. 87)."
    } catch {
        Write-Befund -Id 'M02' -Status 'FEHLGESCHLAGEN' -Text "JSON nicht lesbar: $($_.Exception.Message)"
    }
}

Write-Abschnitt 'TEIL 2c – ENV-Ordner (nur Dateinamen, Variablennamen und Belegt-Status – keine Werte)'

$EnvPfad = Join-Path $ProjektStamm 'env'
if (-not (Test-Path -LiteralPath $EnvPfad -PathType Container)) {
    Write-Befund -Id 'E00' -Status 'NICHT_GEFUNDEN' -Text $EnvPfad
} else {
    $envDateien = @(Get-ChildItem -LiteralPath $EnvPfad -Recurse -Force -ErrorAction SilentlyContinue)
    $nurDateien = @($envDateien | Where-Object { -not $_.PSIsContainer })
    Write-Befund -Id 'E00' -Status 'OK' -Text ("env: {0} Dateien, {1} Ordner" -f $nurDateien.Count, ($envDateien.Count - $nurDateien.Count))

    $links = @($envDateien | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint })
    Write-Befund -Id 'E01' -Status ($(if ($links.Count -eq 0) { 'OK' } else { 'RISIKO' })) -Text ("Verknüpfungen/Reparse-Points in env: {0} (Regel 21.11.: Secrets nur als echte Einträge)" -f $links.Count)

    $verdaechtig = @($envDateien | Where-Object { $_.Name -match '[A-Za-z0-9_\-]{28,}' })
    Write-Befund -Id 'E02' -Status ($(if ($verdaechtig.Count -eq 0) { 'OK' } else { 'SECRET_RISK' })) -Text ("Dateinamen mit möglichem Secret-Muster (≥28 Zeichen am Stück): {0}" -f $verdaechtig.Count)
    foreach ($v in $verdaechtig) { Write-Host ("         {0}" -f (Hide-Geheimnis $v.Name)) -ForegroundColor DarkYellow }

    # Sammel-, Klartext- und Sicherungsdateien in env (Befund 09.12.2026: .env, .env.txt, secrets.MD, *.bak)
    $neben = @($nurDateien | Where-Object { $_.Name -match '^(\.env|combined\.env)$|\.(txt|md|docx?|csv|json)$|\.bak|\.tmp-' })
    if ($neben.Count -eq 0) {
        Write-Befund -Id 'E03' -Status 'OK' -Text 'Keine Sammel-, Klartext- oder Sicherungsdateien in env.'
    } else {
        Write-Befund -Id 'E03' -Status 'SECRET_RISK' -Text ("{0} Sammel-/Klartext-/Sicherungsdateien in env (Regel: nur <anbieter>.env, keine Sammeldateien):" -f $neben.Count)
        foreach ($n in $neben) {
            $rel = [System.IO.Path]::GetRelativePath($EnvPfad, $n.DirectoryName)
            Write-Host ("         {0}\{1}  ({2:yyyy-MM-dd HH:mm})" -f $rel, (Hide-Geheimnis $n.Name), $n.LastWriteTime) -ForegroundColor DarkYellow
        }
    }
    $doppelt = @($nurDateien | Group-Object { $_.Name.ToLowerInvariant() } | Where-Object Count -gt 1)
    if ($doppelt.Count -eq 0) {
        Write-Befund -Id 'E04' -Status 'OK' -Text 'Keine gleichnamigen Dateien in env-Unterordnern.'
    } else {
        foreach ($g in $doppelt) {
            $orte = ($g.Group | ForEach-Object { [System.IO.Path]::GetRelativePath($EnvPfad, $_.DirectoryName) }) -join ', '
            Write-Befund -Id 'E04' -Status 'CONFLICT' -Text ("{0} liegt {1}x vor: {2}" -f (Hide-Geheimnis $g.Group[0].Name), $g.Count, $orte)
        }
    }

    function Get-EnvNamen([string]$Pfad) {
        $erg = [ordered]@{}
        foreach ($zeile in [System.IO.File]::ReadLines($Pfad)) {
            if ($zeile -match '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$') {
                $wert = $Matches[2].Trim().Trim('"').Trim("'")
                $erg[$Matches[1]] = -not [string]::IsNullOrWhiteSpace($wert)
            }
        }
        $Matches = $null
        return $erg
    }

    foreach ($dateiName in @('cloudflare.env', 'anthropic.env', 'tokenplus.env', 'azure.env', 'google.env', 'huggingface.env', 'aws.env', 'discord.env', 'm365.env', 'openai.env', 'tailscale.env', 'infrastructure.env', 'server.env')) {
        $d = Join-Path $EnvPfad $dateiName
        if (-not (Test-Path -LiteralPath $d -PathType Leaf)) {
            Write-Befund -Id 'E10' -Status 'NICHT_GEFUNDEN' -Text "env\$dateiName" -NichtZaehlen
            continue
        }
        $namen = Get-EnvNamen $d
        $liste = ($namen.GetEnumerator() | ForEach-Object { '{0}[{1}]' -f $_.Key, $(if ($_.Value) { 'belegt' } else { 'LEER' }) }) -join ', '
        Write-Befund -Id 'E10' -Status 'OK' -Text ("env\{0}: {1}" -f $dateiName, $(if ($liste) { $liste } else { '(keine Zuweisungen erkannt)' }))
        if ($dateiName -eq 'tokenplus.env') {
            $api = $namen.Contains('TOKENPLUS_API_KEY') -and $namen['TOKENPLUS_API_KEY']
            $mgmt = $namen.Contains('TOKENPLUS_MANAGEMENT_API_KEY') -and $namen['TOKENPLUS_MANAGEMENT_API_KEY']
            Write-Befund -Id 'E11' -Status ($(if ($api) { 'OK' } else { 'NEEDS_TEST' })) -Text "TOKENPLUS_API_KEY belegt=$api; TOKENPLUS_MANAGEMENT_API_KEY belegt=$mgmt (Verwaltungsschlüssel nie als Modell-Key)."
        }
        if ($dateiName -eq 'aws.env') {
            Write-Befund -Id 'E12' -Status 'SECRET_RISK' -Text 'aws.env vorhanden – laut Q04 Root-Schlüssel, ROTATION_REQUIRED bis Rotation belegt (R3).'
        }
    }
}

Write-Abschnitt 'TEIL 2d – SSH-Ablage (nur Namen und Anzahl)'

$SshPfad = Join-Path $ProjektStamm '.ssh'
if (Test-Path -LiteralPath $SshPfad -PathType Container) {
    $sshDateien = @(Get-ChildItem -LiteralPath $SshPfad -File -Force -ErrorAction SilentlyContinue)
    $priv = @($sshDateien | Where-Object { $_.Name -match '^id_' -and $_.Extension -ne '.pub' })
    Write-Befund -Id 'S01' -Status 'OK' -Text ("Projekt-.ssh: {0} Dateien, davon {1} private Schlüssel (id_*). config vorhanden={2}" -f $sshDateien.Count, $priv.Count, (Test-Path -LiteralPath (Join-Path $SshPfad 'config')))
} else {
    Write-Befund -Id 'S01' -Status 'NICHT_GEFUNDEN' -Text $SshPfad
}
$profilSsh = Join-Path $HOME '.ssh'
if (Test-Path -LiteralPath $profilSsh -PathType Container) {
    $pp = @(Get-ChildItem -LiteralPath $profilSsh -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^id_' -and $_.Extension -ne '.pub' })
    Write-Befund -Id 'S02' -Status ($(if ($pp.Count -eq 0) { 'OK' } else { 'RISIKO' })) -Text ("Private Schlüssel im Benutzerprofil {0}: {1} (Regel 21.11.: gehören nach Projekt-.ssh; Q01: 5 Konflikte offen)" -f $profilSsh, $pp.Count)
}
$cn = [Environment]::MachineName
Write-Befund -Id 'S03' -Status ($(if ($cn -ceq 'carpuncle-pc') { 'OK' } else { 'CONFLICT' })) -Text "C-HOSTNAME: Rechnername '$cn' gegen Soll-Alias 'carpuncle-pc' (Groß-/Kleinschreibung)."

if ($IsWindows) {
    # Befund 09.12.2026: ssh vom Laptop zum PC (LAN, Port 22) läuft in einen Timeout, obwohl sshd läuft.
    try {
        $svc = Get-Service -Name sshd -ErrorAction Stop
        Write-Befund -Id 'S04' -Status ($(if ($svc.Status -eq 'Running') { 'OK' } else { 'NEEDS_TEST' })) -Text ("sshd: {0}, Starttyp {1}" -f $svc.Status, $svc.StartType)
    } catch { Write-Befund -Id 'S04' -Status 'NICHT_GEFUNDEN' -Text 'Dienst sshd' }
    try {
        $lausch = @(Get-NetTCPConnection -LocalPort 22 -State Listen -ErrorAction Stop | ForEach-Object { $_.LocalAddress } | Sort-Object -Unique)
        Write-Befund -Id 'S05' -Status ($(if ($lausch.Count) { 'OK' } else { 'FEHLGESCHLAGEN' })) -Text ("Port 22 lauscht auf: {0}" -f $(if ($lausch.Count) { $lausch -join ', ' } else { 'nichts' }))
    } catch { Write-Befund -Id 'S05' -Status 'FEHLGESCHLAGEN' -Text 'Port 22 lauscht nicht.' }
    try {
        $netzprofile = @(Get-NetConnectionProfile -ErrorAction Stop | ForEach-Object { '{0}={1}' -f $_.InterfaceAlias, $_.NetworkCategory })
        Write-Befund -Id 'S06' -Status 'LIVE_VERIFIED' -Text ("Netzwerkprofile: {0}" -f ($netzprofile -join '; '))
        $regeln = @(Get-NetFirewallRule -Direction Inbound -Enabled True -ErrorAction Stop |
            Where-Object { $_.DisplayName -match 'ssh' -or $_.Name -match 'ssh' })
        if ($regeln.Count -eq 0) {
            Write-Befund -Id 'S07' -Status 'FEHLGESCHLAGEN' -Text 'Keine aktive eingehende Firewallregel mit "ssh" im Namen – möglicher Grund für den Timeout Laptop → PC.'
        } else {
            foreach ($r in $regeln) {
                $pf = $r | Get-NetFirewallPortFilter
                $af = $r | Get-NetFirewallAddressFilter
                Write-Befund -Id 'S07' -Status 'LIVE_VERIFIED' -Text ("Firewall '{0}': {1}, Profil {2}, Port {3}, Quelle {4}" -f $r.DisplayName, $r.Action, $r.Profile, ($pf.LocalPort -join ','), ($af.RemoteAddress -join ','))
            }
        }
    } catch { Write-Befund -Id 'S06' -Status 'NEEDS_TEST' -Text ("Firewall/Netzprofil nicht lesbar: {0}" -f $_.Exception.Message) }
}

# ---------------------------------------------------------------------------------------------
# TEIL 2e – Öffentliche Endpunkte (GET ohne Anmeldung, keine Umleitung folgen)
# ---------------------------------------------------------------------------------------------

if (-not $OhneNetz) {
    Write-Abschnitt 'TEIL 2e – Öffentliche Endpunkte (nur GET, ohne Token)'
    $Endpunkte = @(
        @('N01','https://lana-ki.de',            '200; kleine Startseite, kein Handbuch (C10)'),
        @('N02','https://docs.lana-ki.de',       '302 auf Access-Login (C09)'),
        @('N03','https://gateway.lana-ki.de/mcp','401 mit Bearer-Challenge (Q02 29.11.) – beweist nur Erreichbarkeit'),
        @('N04','https://auth.lana-ki.de',       'TLS ok (C15); Wurzel 404 ist kein Fehler'),
        @('N05','https://memory.lana-ki.de/health','200 (Q01 21.11.)'),
        @('N06','https://memory.gateway.lana-ki.de','undokumentierte Route (C04)'),
        @('N07','https://carpu.eu',              'heute Landing "carpuncle-vps"; Soll: Spiel-App (C11)'),
        @('N08','https://app.carpu.eu',          'läuft über Cloudflare Tunnel lana-cloud (C07)'),
        @('N09','https://lana-ki.app',           '200 Landing'),
        @('N10','https://carpu.org',             '200 Landing'),
        @('N11','https://carpuncle.eu',          '200 Landing'),
        @('N12','https://carpuncle.de',          'Bot-Schutz (C17)')
    )
    # HttpClient statt Invoke-WebRequest: PowerShell 7.4+ wirft bei Umleitungen trotz -SkipHttpErrorCheck.
    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $client = [System.Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSek)
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('Lana-R0-Abgleich/1.0')
    try {
        foreach ($e in $Endpunkte) {
            try {
                $resp = $client.GetAsync($e[1]).GetAwaiter().GetResult()
                $body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                $code = [int]$resp.StatusCode
                $len = [Text.Encoding]::UTF8.GetByteCount($body)
                $titel = ''
                if ($body -match '<title>([^<]{0,80})') { $titel = " Titel='$($Matches[1].Trim())'" }
                $ziel = ''
                if ($null -ne $resp.Headers.Location) { $ziel = ' → ' + ($resp.Headers.Location.ToString() -replace '\?.*$', '?…') }
                $auth = ''
                if ($resp.Headers.WwwAuthenticate.Count -gt 0) { $auth = ' WWW-Authenticate=' + ($resp.Headers.WwwAuthenticate | Select-Object -First 1).Scheme }
                $st = 'LIVE_VERIFIED'
                if ($e[0] -eq 'N01' -and ($code -ne 200 -or $len -gt 500000)) { $st = 'FAIL' }
                if ($e[0] -eq 'N02') { $st = if ($code -in 302, 303 -and $ziel -match 'cloudflareaccess') { 'PASS' } else { 'FAIL' } }
                if ($e[0] -eq 'N03') { $st = if ($code -eq 401 -and $auth -match 'Bearer') { 'PASS' } else { 'NEEDS_TEST' } }
                Write-Befund -Id $e[0] -Status $st -Text ("{0} → HTTP {1}, {2:N0} B{3}{4}{5}   [Erwartet: {6}]" -f $e[1], $code, $len, $titel, $ziel, $auth, $e[2]) -Bereich 'Netz'
                $resp.Dispose()
            } catch {
                $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
                Write-Befund -Id $e[0] -Status 'FEHLGESCHLAGEN' -Text ("{0} → {1}   [Erwartet: {2}]" -f $e[1], $msg, $e[2]) -Bereich 'Netz'
            }
        }
    } finally {
        $client.Dispose()
    }
    $global:Matches = $null
}

# ---------------------------------------------------------------------------------------------
# TEIL 2f – Linux-Knoten per SSH (BatchMode, nur lesende Befehle)
# ---------------------------------------------------------------------------------------------

if (-not $OhneSsh) {
    Write-Abschnitt 'TEIL 2f – Linux-Knoten (ssh BatchMode, nur lesend: Hostname, OS, CPU/RAM, Dienste, Ports)'
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
        Write-Befund -Id 'L00' -Status 'BLOCKED' -Text 'ssh.exe nicht gefunden.' -Bereich 'SSH'
    } else {
        $sshConfig = Join-Path $SshPfad 'config'
        $cfgArg = @()
        if (Test-Path -LiteralPath $sshConfig -PathType Leaf) { $cfgArg = @('-F', $sshConfig) }

        # Remote-Befehl (bash, rein lesend). Als Base64-Konstante, damit kein Quoting zwischen Windows und
        # Linux bricht und das Skript ohne Here-String in einem Block eingefügt werden kann. Klartext:
        #   echo "HOST=$(hostnamectl --static 2>/dev/null || hostname)"
        #   . /etc/os-release 2>/dev/null; echo "OS=${PRETTY_NAME:-unbekannt}"
        #   echo "BENUTZER=$(id -un) UID=$(id -u)"
        #   for t in sudo curl wget apt-get tailscale python3; do printf '%s=%s ' "$t" "$(command -v $t >/dev/null 2>&1 && echo ja || echo FEHLT)"; done; echo
        #   echo "CPU=$(nproc) Threads"
        #   free -m | awk '/^Mem:/{printf "RAM=%.1f GB gesamt, %.1f GB verfuegbar\n",$2/1024,$7/1024}'
        #   echo "DIENSTE:"
        #   systemctl list-units --type=service --all --no-legend --plain 'lana*' 'llama*' 'carpu*' 'tailscale*' 2>/dev/null | awk '{print "  "$1" "$3"/"$4}'
        #   echo "PORTS:"
        #   ss -ltnH 2>/dev/null | awk '{print $4}' | grep -E ':(22|7534|8030|8080|18080|18101|22222)$' | sort -u | sed 's/^/  /'
        #   echo "HOSTS-EINTRAEGE:"
        #   grep -E 'lana-ki\.de' /etc/hosts 2>/dev/null | sed 's/^/  /' || true
        $b64 = 'ZWNobyAiSE9TVD0kKGhvc3RuYW1lY3RsIC0tc3RhdGljIDI+L2Rldi9udWxsIHx8IGhvc3RuYW1lKSIKLiAvZXRjL29zLXJlbGVhc2UgMj4vZGV2L251bGw7IGVjaG8gIk9TPSR7UFJFVFRZX05BTUU6LXVuYmVrYW5udH0iCmVjaG8gIkJFTlVUWkVSPSQoaWQgLXVuKSBVSUQ9JChpZCAtdSkiCmZvciB0IGluIHN1ZG8gY3VybCB3Z2V0IGFwdC1nZXQgdGFpbHNjYWxlIHB5dGhvbjM7IGRvIHByaW50ZiAnJXM9JXMgJyAiJHQiICIkKGNvbW1hbmQgLXYgJHQgPi9kZXYvbnVsbCAyPiYxICYmIGVjaG8gamEgfHwgZWNobyBGRUhMVCkiOyBkb25lOyBlY2hvCmVjaG8gIkNQVT0kKG5wcm9jKSBUaHJlYWRzIgpmcmVlIC1tIHwgYXdrICcvXk1lbTove3ByaW50ZiAiUkFNPSUuMWYgR0IgZ2VzYW10LCAlLjFmIEdCIHZlcmZ1ZWdiYXJcbiIsJDIvMTAyNCwkNy8xMDI0fScKZWNobyAiRElFTlNURToiCnN5c3RlbWN0bCBsaXN0LXVuaXRzIC0tdHlwZT1zZXJ2aWNlIC0tYWxsIC0tbm8tbGVnZW5kIC0tcGxhaW4gJ2xhbmEqJyAnbGxhbWEqJyAnY2FycHUqJyAndGFpbHNjYWxlKicgMj4vZGV2L251bGwgfCBhd2sgJ3twcmludCAiICAiJDEiICIkMyIvIiQ0fScKZWNobyAiUE9SVFM6IgpzcyAtbHRuSCAyPi9kZXYvbnVsbCB8IGF3ayAne3ByaW50ICQ0fScgfCBncmVwIC1FICc6KDIyfDc1MzR8ODAzMHw4MDgwfDE4MDgwfDE4MTAxfDIyMjIyKSQnIHwgc29ydCAtdSB8IHNlZCAncy9eLyAgLycKZWNobyAiSE9TVFMtRUlOVFJBRUdFOiIKZ3JlcCAtRSAnbGFuYS1raVwuZGUnIC9ldGMvaG9zdHMgMj4vZGV2L251bGwgfCBzZWQgJ3MvXi8gIC8nIHx8IHRydWUK'
        $befehl = "echo $b64 | base64 -d | bash"

        $Knoten = @(
            @('L01','carpuncle-cloud',  'Q02: 16 Kerne/32 GB, lana-ki.service aktiv, Qwen3-4B läuft; kein carpu-world-Dienst aktiv'),
            @('L02','carpuncle-server', 'Q02: 12 Kerne/24 GB, carpu-world.service aktiv (Port 18080), lana-ki.service; Minecraft-Host – nur lesen'),
            @('L03','carpuncle-vps',    'Q02: 4 Kerne/7,9 GB, lana-ki.service'),
            @('L04','carpuncle-laptop', 'Q02: lana-backend Port 8030 auf allen Schnittstellen (B15), lana-mcp-http; /etc/hosts lenkt *.lana-ki.de auf 127.0.0.1 (Q01); 09.12.: sudo und curl fehlen, Adresse 192.168.2.x statt dokumentiert 192.168.1.x')
        )
        foreach ($k in $Knoten) {
            $alias = $k[1]
            try {
                $g = & ssh @cfgArg -G $alias 2>$null
                $hn = ($g | Where-Object { $_ -match '^hostname ' } | Select-Object -First 1) -replace '^hostname ', ''
                $us = ($g | Where-Object { $_ -match '^user ' } | Select-Object -First 1) -replace '^user ', ''
                Write-Host ''
                Write-Host ("--- {0}  (ssh -G: hostname={1}, user={2})   Doku: {3}" -f $alias, $hn, $us, $k[2]) -ForegroundColor White
                $out = & ssh @cfgArg -o BatchMode=yes -o ConnectTimeout=$TimeoutSek -o StrictHostKeyChecking=yes $alias $befehl 2>&1
                if ($LASTEXITCODE -ne 0) {
                    Write-Befund -Id $k[0] -Status 'FEHLGESCHLAGEN' -Text ("{0}: ssh Exitcode {1}: {2}" -f $alias, $LASTEXITCODE, (($out | Select-Object -Last 2) -join ' ')) -Bereich 'SSH'
                    continue
                }
                $out | ForEach-Object { Write-Host "    $_" }
                $text = $out -join "`n"
                $istHost = if ($text -match 'HOST=(\S+)') { $Matches[1] } else { '?' }
                $st = if ($istHost -ceq $alias) { 'LIVE_VERIFIED' } else { 'CONFLICT' }
                Write-Befund -Id $k[0] -Status $st -Text ("{0}: Hostname ist '{1}' (Soll = Alias, A-14)" -f $alias, $istHost) -Bereich 'SSH'
                if ($text -match '0\.0\.0\.0:8030|\*:8030|\[::\]:8030') {
                    Write-Befund -Id $k[0] -Status 'RISIKO' -Text "${alias}: Port 8030 lauscht auf allen Schnittstellen (B15)." -Bereich 'SSH'
                }
                if ($text -match 'lana-ki\.service\s+\S+/running') {
                    Write-Befund -Id $k[0] -Status 'LIVE_VERIFIED' -Text "${alias}: lana-ki.service läuft (K07)." -Bereich 'SSH'
                }
                if ($text -match 'carpu-world\.service\s+\S+/running') {
                    Write-Befund -Id $k[0] -Status 'LIVE_VERIFIED' -Text "${alias}: carpu-world.service läuft." -Bereich 'SSH'
                }
            } catch {
                Write-Befund -Id $k[0] -Status 'FEHLGESCHLAGEN' -Text ("{0}: {1}" -f $alias, $_.Exception.Message) -Bereich 'SSH'
            }
            $global:Matches = $null
        }
    }
}

# ---------------------------------------------------------------------------------------------
# Zusammenfassung
# ---------------------------------------------------------------------------------------------

Write-Abschnitt 'ZUSAMMENFASSUNG'

$Script:Ergebnisse | Group-Object Status | Sort-Object Count -Descending | ForEach-Object {
    Write-Host ('{0,-16} {1,4}' -f $_.Name, $_.Count) -ForegroundColor (Get-StatusFarbe $_.Name)
}

Write-Host ''
Write-Host 'Wichtigste Befunde (Nachweis 08.12.2026):' -ForegroundColor Cyan
@(
    '1. FRIST HEUTE: Azure-Startguthaben verfällt 08.12.2026; Löschung des gpt-5-mini-Deployments (07.12., 12:00) unbelegt → im Azure-Portal lesend prüfen.'
    '2. Zwei Cloudflare Tunnel aktiv (lana-pixel-ssh 24.11., lana-cloud 30.11.) – beide nach dem Tunnelverbot vom 13.11. entstanden (K01/C07).'
    '3. AI Gateway lana-ai-gateway ohne Authentifizierung (C08); Access-App "Lana" ist nur Lesezeichen (C09).'
    '4. D1 lana-memory: 6 Tabellen, 242 facts / 13 decisions – Repo-Angabe "7 Tabellen" falsch; character_memory leer (C05/C06).'
    '5. KI Game: keine Spiel-App auf carpu.eu, keine Pages-App; Spielbasis (Aria/Nova/SQLite vs. 0 Seeds/D1) widersprüchlich (K02/K03).'
    '6. Undokumentiert: Worker lana-ki-landing-en-test (07.12.), Route memory.gateway.lana-ki.de, R2/KV-Bestand (C02/C04/C13).'
) | ForEach-Object { Write-Host "  $_" }

Write-Host ''
Write-Host 'Kleinste offene Entscheidungen (keine davon wird von diesem Skript ausgeführt):' -ForegroundColor Cyan
@(
    'E-A  Tunnel lana-cloud (app.carpu.eu) und lana-pixel-ssh: behalten als Bestand oder Rückbau planen (R3)?'
    'E-B  Spiel V0.1: Basis carpu-world/SQLite mit Aria+Nova ODER Neustart mit 0 Seed-Figuren und eigener Spiel-D1?'
    'E-C  Modellweg P0: llama-server/Qwen3 ODER Workers AI ODER Azure gpt-5-mini (Adult-Ausschluss beachten)?'
    'E-D  AI Gateway Authentifizierung einschalten (Vorlage Q01 33.4, R3)?'
    'E-E  Repo-CLAUDE.md an Entscheidung 21.11. anpassen ("kein ssh -R" → nur Cloudflare Tunnel verboten)?'
) | ForEach-Object { Write-Host "  $_" }

Write-Host ''
Write-Host 'Geändert: nichts | Geprüft: 13 Quellen, Cloudflare-Inventar (08.12.), dieser PC, öffentliche Endpunkte, SSH-Knoten (sofern nicht übersprungen)' -ForegroundColor DarkGray
Write-Host 'status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false | production_deploy=false' -ForegroundColor Green
