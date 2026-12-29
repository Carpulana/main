#Requires -Version 7
<#
.SYNOPSIS
    Lana KI – Umgebungsabgleich 29.12.2026 (nur lesend, R0).

.DESCRIPTION
    Prüft den Ist-Stand gegen die Cloudflare-Messung vom 29.12.2026, 21:29–21:31 Europe/Berlin.
    Teil A: Projektstamm, Tools-Pfad, kanonische Dateien, Master-State nur Revision, Vorhandensein
            des Rettungsskripts aus dem Chat (wird nicht ausgeführt).
    Teil B: öffentliche Endpunkte ohne Token, ohne Umleitung folgen.
    Teil C: SSH-Aliasse nur lesen, wenn .ssh\config existiert. Kein Login-Versuch ohne BatchMode.

    Schreibt nichts. Gibt keine ENV-Werte, Tokens, Kennwörter oder Schlüssel aus.
    Es gibt keinen -Apply-Pfad.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaUmgebungAbgleich-20261229.ps1"

.EXAMPLE
    pwsh -NoProfile -File ".\Get-LanaUmgebungAbgleich-20261229.ps1" -OhneSsh
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string]$ProjektStamm = 'C:\Carpuncle Cloud\Lana KI',
    [ValidateNotNullOrEmpty()][string]$ToolsPfad = 'C:\Carpuncle Cloud\Tools',
    [switch]$OhneNetz,
    [switch]$OhneSsh,
    [ValidateRange(3, 60)][int]$TimeoutSek = 12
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
        '^(PASS|OK|LIVE_VERIFIED)$' { 'Green' }
        '^(FAIL|FEHLGESCHLAGEN)$' { 'Red' }
        '^(WIDERSPRUCH|CONFLICT|RISIKO)$' { 'Magenta' }
        '^(NEEDS_TEST|NICHT_GEFUNDEN|BLOCKED|NICHT AUSGEFÜHRT)$' { 'Yellow' }
        default { 'Gray' }
    }
}

function Test-LokalPfad {
    param(
        [Parameter(Mandatory)][string]$Pfad,
        [ValidateSet('Any', 'Container', 'Leaf')][string]$Art = 'Any'
    )
    try {
        if ($Art -eq 'Any') { return [bool](Test-Path -LiteralPath $Pfad) }
        return [bool](Test-Path -LiteralPath $Pfad -PathType $Art)
    } catch {
        return $false
    }
}

function Join-LokalPfad {
    param(
        [Parameter(Mandatory)][string]$Basis,
        [Parameter(Mandatory)][string]$Kind
    )
    $trenner = if ($Basis -match '^[A-Za-z]:\\' -or $Basis.Contains('\')) { '\' } else { [IO.Path]::DirectorySeparatorChar }
    $kindNormalisiert = $Kind.TrimStart('\', '/').Replace('\', [string]$trenner).Replace('/', [string]$trenner)
    return ($Basis.TrimEnd('\', '/') + $trenner + $kindNormalisiert)
}

function Write-Befund {
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][string]$Text
    )
    Write-Host ('{0,-8} ' -f $Id) -NoNewline -ForegroundColor White
    Write-Host ('{0,-18} ' -f $Status) -NoNewline -ForegroundColor (Get-StatusFarbe $Status)
    Write-Host $Text
    $Script:Ergebnisse.Add([pscustomobject]@{ Id = $Id; Status = $Status; Text = $Text })
}

Write-Host ''
Write-Host 'Lana KI – Umgebungsabgleich 29.12.2026 (R0, nur lesend, schreibt nichts)' -ForegroundColor Cyan
Write-Host ("Lauf: {0:yyyy-MM-dd HH:mm:ss}  Rechner: {1}  PowerShell {2}" -f (Get-Date), [Environment]::MachineName, $PSVersionTable.PSVersion)

Write-Abschnitt 'TEIL A – Projektstamm und lokale Dateien'

$StammOk = Test-LokalPfad -Pfad $ProjektStamm -Art Container
if ($StammOk) {
    Write-Befund 'A00' 'OK' "Projektstamm vorhanden: $ProjektStamm"
} else {
    Write-Befund 'A00' 'NICHT_GEFUNDEN' "Projektstamm nicht gefunden: $ProjektStamm – lokale Prüfungen übersprungen."
}

$ToolsInnenPfad = Join-LokalPfad $ProjektStamm 'Tools'
$ToolsAussen = Test-LokalPfad -Pfad $ToolsPfad -Art Container
$ToolsInnen = Test-LokalPfad -Pfad $ToolsInnenPfad -Art Container
$ToolsStatus = if ($ToolsAussen -and $ToolsInnen) { 'WIDERSPRUCH' } elseif ($ToolsAussen -or $ToolsInnen) { 'OK' } else { 'NICHT_GEFUNDEN' }
Write-Befund 'A01' $ToolsStatus "W1 Tools: '$ToolsPfad' vorhanden=$ToolsAussen; '$ToolsInnenPfad' vorhanden=$ToolsInnen"

$PwshKandidaten = @(
    (Join-LokalPfad $ProjektStamm 'Tools\pwsh\pwsh.exe'),
    (Join-LokalPfad $ToolsPfad 'pwsh\pwsh.exe')
)
foreach ($p in $PwshKandidaten) {
    $da = Test-LokalPfad -Pfad $p -Art Leaf
    Write-Befund 'A02' $(if ($da) { 'OK' } else { 'NICHT_GEFUNDEN' }) "pwsh.exe vorhanden=$da  $p"
}

if ($StammOk) {
    $Kanonisch = @(
        'Globale-Ablage.html', 'MEMORY.md', 'README.md', 'Systemanweisungen.md',
        'AGENTS.md', 'config\lana-master-state.json'
    )
    $i = 0
    foreach ($rel in $Kanonisch) {
        $i++
        $voll = Join-LokalPfad $ProjektStamm $rel
        $id = 'A{0:D2}' -f (10 + $i)
        if (Test-LokalPfad -Pfad $voll -Art Leaf) {
            $item = Get-Item -LiteralPath $voll
            Write-Befund $id 'OK' ("{0}  ({1:N0} B, geändert {2:yyyy-MM-dd HH:mm})" -f $rel, $item.Length, $item.LastWriteTime)
        } else {
            Write-Befund $id 'NICHT_GEFUNDEN' $rel
        }
    }

    $Master = Join-LokalPfad $ProjektStamm 'config\lana-master-state.json'
    if (Test-LokalPfad -Pfad $Master -Art Leaf) {
        try {
            $json = Get-Content -LiteralPath $Master -Raw -Encoding utf8 | ConvertFrom-Json -Depth 20
            $rev = @()
            foreach ($name in @('revision', 'rev', 'schema', 'updated_at', 'updated')) {
                $prop = $json.PSObject.Properties[$name]
                if ($null -ne $prop -and ($prop.Value -is [string] -or $prop.Value -is [int] -or $prop.Value -is [long] -or $prop.Value -is [double] -or $prop.Value -is [datetime])) {
                    $wert = if ($prop.Value -is [datetime]) { $prop.Value.ToString('o', [Globalization.CultureInfo]::InvariantCulture) } else { $prop.Value }
                    $rev += "$name=$wert"
                }
            }
            if ($rev.Count -eq 0) {
                Write-Befund 'A20' 'NEEDS_TEST' ('Keine Revisionsfelder oben. Schlüssel: ' + (($json.PSObject.Properties.Name) -join ', '))
            } else {
                Write-Befund 'A20' 'LIVE_VERIFIED' ('Master-State: ' + ($rev -join ' | '))
            }
        } catch {
            Write-Befund 'A20' 'FEHLGESCHLAGEN' "Master-State nicht lesbar: $($_.Exception.Message)"
        }
    }

    $Rettung = Join-LokalPfad $ProjektStamm 'audit\LANA-20261229-002\Invoke-LanaRescueTools-Boot2.ps1'
    if (Test-LokalPfad -Pfad $Rettung -Art Leaf) {
        $ri = Get-Item -LiteralPath $Rettung
        Write-Befund 'A30' 'OK' ("Rettungsskript vorhanden, nicht ausgeführt: {0} ({1:N0} B, {2:yyyy-MM-dd HH:mm})" -f $Rettung, $ri.Length, $ri.LastWriteTime)
    } else {
        Write-Befund 'A30' 'NICHT_GEFUNDEN' "Rettungsskript nicht vorhanden (nicht ausgeführt): $Rettung"
    }
}

Write-Abschnitt 'TEIL B – öffentliche Endpunkte (GET, kein Token, keine Umleitung)'

if ($OhneNetz) {
    Write-Befund 'B00' 'NICHT AUSGEFÜHRT' 'Netzprüfung übersprungen (-OhneNetz).'
} else {
    $Endpunkte = @(
        @{ Id = 'B01'; Url = 'https://gateway.lana-ki.de/'; Erwartet = '200 JSON status=ok, mcp_endpoint=/mcp' },
        @{ Id = 'B02'; Url = 'https://gateway.lana-ki.de/mcp'; Erwartet = '401 missing_token, WWW-Authenticate Bearer' },
        @{ Id = 'B03'; Url = 'https://gateway.lana-ki.app/mcp'; Erwartet = '401 missing_token, WWW-Authenticate Bearer' },
        @{ Id = 'B04'; Url = 'https://gateway.lana-ki.de/.well-known/oauth-protected-resource'; Erwartet = '200 resource https://gateway.lana-ki.de/mcp' },
        @{ Id = 'B05'; Url = 'https://auth.lana-ki.de/.well-known/oauth-authorization-server'; Erwartet = '200 issuer https://auth.lana-ki.de' },
        @{ Id = 'B06'; Url = 'https://auth.lana-ki.de/oauth2/authorize'; Erwartet = '302 auf Cloudflare Access; Team-Host manuell prüfen' },
        @{ Id = 'B07'; Url = 'https://docs.lana-ki.de'; Erwartet = '302 auf Cloudflare Access; Team-Host manuell prüfen' },
        @{ Id = 'B08'; Url = 'https://memory.lana-ki.de/health'; Erwartet = '200 service=lana-memory' },
        @{ Id = 'B09'; Url = 'https://gateway.lana-ki.de/webhooks/cloudflare'; Erwartet = '405 Allow POST (vorhandener Webhook, nicht webhook.lana-ki.app)' },
        @{ Id = 'B10'; Url = 'https://webhook.lana-ki.app/'; Erwartet = 'am 29.12. kein Zoneneintrag; Handshake ohne Zertifikat' },
        @{ Id = 'B11'; Url = 'https://hub.lana-ki.app/'; Erwartet = '200 Titel Lana Hub, kein Access-Login' },
        @{ Id = 'B12'; Url = 'https://hub.lana-ki.app/health'; Erwartet = '401 Bearer realm=lana-hub' },
        @{ Id = 'B13'; Url = 'https://lana-ki.de'; Erwartet = '200 kleine Startseite' },
        @{ Id = 'B14'; Url = 'https://lana-ki.app'; Erwartet = '200 Landing' },
        @{ Id = 'B15'; Url = 'https://carpu.eu'; Erwartet = '200 Landing, nicht die Spiel-App' },
        @{ Id = 'B16'; Url = 'https://app.carpu.eu'; Erwartet = '502 (Tunnel lana-cloud)' },
        @{ Id = 'B17'; Url = 'https://carpu.org'; Erwartet = 'Landing oder Bot-Schutz, kein Wildcard-Worker' }
    )

    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.AllowAutoRedirect = $false
    $client = [System.Net.Http.HttpClient]::new($handler)
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSek)
    $client.DefaultRequestHeaders.UserAgent.ParseAdd('Lana-R0-Umgebung/20261229')
    try {
        foreach ($e in $Endpunkte) {
            try {
                $resp = $client.GetAsync($e.Url).GetAwaiter().GetResult()
                $body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                $code = [int]$resp.StatusCode
                $len = [Text.Encoding]::UTF8.GetByteCount($body)
                $titel = ''
                if ($body -match '<title>([^<]{0,80})') { $titel = " Titel='$($Matches[1].Trim())'" }
                $ziel = ''
                if ($null -ne $resp.Headers.Location) {
                    $ziel = ' → ' + ($resp.Headers.Location.ToString() -replace '\?.*$', '?…')
                }
                $auth = ''
                if ($resp.Headers.WwwAuthenticate.Count -gt 0) {
                    $erst = $resp.Headers.WwwAuthenticate | Select-Object -First 1
                    $auth = ' WWW-Authenticate=' + $erst.Scheme
                    if ($erst.Parameter) { $auth += ' ' + (($erst.Parameter -replace '\?.*$', '?…')) }
                }
                $allow = ''
                if ($resp.Content.Headers.Allow.Count -gt 0) { $allow = ' Allow=' + ($resp.Content.Headers.Allow -join ',') }
                $st = 'NEEDS_TEST'
                if ($e.Id -in 'B01', 'B04', 'B05', 'B08') {
                    $daten = $null
                    try { $daten = ConvertFrom-Json -InputObject $body -AsHashtable -ErrorAction Stop } catch { }
                    $gueltig = $false
                    if ($daten -is [System.Collections.IDictionary]) {
                        switch ($e.Id) {
                            'B01' { $gueltig = $daten['status'] -is [string] -and $daten['status'] -ceq 'ok' -and $daten['mcp_endpoint'] -is [string] -and $daten['mcp_endpoint'] -ceq '/mcp' }
                            'B04' { $gueltig = $daten['resource'] -is [string] -and $daten['resource'] -ceq 'https://gateway.lana-ki.de/mcp' }
                            'B05' { $gueltig = $daten['issuer'] -is [string] -and $daten['issuer'] -ceq 'https://auth.lana-ki.de' }
                            'B08' { $gueltig = $daten['service'] -is [string] -and $daten['service'] -ceq 'lana-memory' }
                        }
                    }
                    $st = if ($code -eq 200 -and $gueltig) { 'PASS' } else { 'FEHLGESCHLAGEN' }
                }
                if ($e.Id -eq 'B02' -or $e.Id -eq 'B03') { $st = if ($code -eq 401 -and $auth -match 'Bearer') { 'PASS' } else { 'FEHLGESCHLAGEN' } }
                if ($e.Id -eq 'B06' -or $e.Id -eq 'B07') {
                    $location = $resp.Headers.Location
                    $st = if ($code -in 302, 303 -and $null -ne $location -and $location.IsAbsoluteUri -and $location.Scheme -eq 'https') { 'NEEDS_TEST' } else { 'FEHLGESCHLAGEN' }
                }
                if ($e.Id -eq 'B09') { $st = if ($code -eq 405 -and $resp.Content.Headers.Allow -contains 'POST') { 'PASS' } else { 'FEHLGESCHLAGEN' } }
                if ($e.Id -eq 'B10') { $st = 'NEEDS_TEST' }
                if ($e.Id -eq 'B11') { $st = if ($code -eq 200 -and $titel -match 'Lana Hub') { 'RISIKO' } else { 'NEEDS_TEST' } }
                if ($e.Id -eq 'B12') {
                    $hatAuth = @($resp.Headers.WwwAuthenticate | Where-Object { $_.Scheme -ieq 'Bearer' -and $_.Parameter -match '(?:^|,)\s*realm\s*=\s*"?lana-hub"?(?:\s*,|$)' }).Count -gt 0
                    $st = if ($code -eq 401 -and $hatAuth) { 'PASS' } else { 'FEHLGESCHLAGEN' }
                }
                if ($e.Id -in 'B13', 'B14', 'B15') { $st = if ($code -eq 200) { 'NEEDS_TEST' } else { 'FEHLGESCHLAGEN' } }
                if ($e.Id -eq 'B16') { $st = if ($code -eq 502) { 'FEHLGESCHLAGEN' } else { 'NEEDS_TEST' } }
                Write-Befund $e.Id $st ("{0} → HTTP {1}, {2:N0} B{3}{4}{5}{6}   [Erwartet: {7}]" -f $e.Url, $code, $len, $titel, $ziel, $auth, $allow, $e.Erwartet)
                $resp.Dispose()
            } catch {
                $msg = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
                $st = if ($e.Id -eq 'B10') { 'FEHLGESCHLAGEN' } else { 'FEHLGESCHLAGEN' }
                Write-Befund $e.Id $st ("{0} → {1}   [Erwartet: {2}]" -f $e.Url, $msg, $e.Erwartet)
            }
        }
    } finally {
        $client.Dispose()
    }
}

Write-Abschnitt 'TEIL C – SSH-Aliasse (BatchMode, nur Hostname)'

if ($OhneSsh) {
    Write-Befund 'C00' 'NICHT AUSGEFÜHRT' 'SSH übersprungen (-OhneSsh).'
} elseif (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
    Write-Befund 'C00' 'BLOCKED' 'ssh nicht gefunden.'
} else {
    $sshConfig = Join-LokalPfad $ProjektStamm '.ssh\config'
    if (-not (Test-LokalPfad -Pfad $sshConfig -Art Leaf)) {
        Write-Befund 'C00' 'NICHT_GEFUNDEN' "SSH-Config nicht vorhanden: $sshConfig"
    } else {
        $aliase = [System.Collections.Generic.List[string]]::new()
        foreach ($zeile in [System.IO.File]::ReadLines($sshConfig)) {
            if ($zeile -match '^\s*Host\s+(.+)$') {
                foreach ($name in ($Matches[1] -split '\s+')) {
                    if ($name -notmatch '[*?]' -and $name -match '^carpuncle-') { $aliase.Add($name) }
                }
            }
        }
        if ($aliase.Count -eq 0) {
            Write-Befund 'C00' 'NICHT_GEFUNDEN' 'Keine Host-Aliasse carpuncle-* in der Projekt-SSH-Config.'
        }
        $nr = 0
        foreach ($alias in ($aliase | Select-Object -Unique)) {
            $nr++
            $id = 'C{0:D2}' -f $nr
            $out = & ssh -F $sshConfig -o BatchMode=yes -o ConnectTimeout=$TimeoutSek -o StrictHostKeyChecking=yes -o UpdateHostKeys=no $alias 'hostnamectl --static 2>/dev/null || hostname' 2>$null
            if ($LASTEXITCODE -ne 0) {
                Write-Befund $id 'FEHLGESCHLAGEN' ("{0}: ssh Exit {1}" -f $alias, $LASTEXITCODE)
                continue
            }
            $hostName = $out | Select-Object -First 1
            if ($null -eq $hostName -or [string]::IsNullOrWhiteSpace([string]$hostName)) {
                Write-Befund $id 'FEHLGESCHLAGEN' ("{0}: ssh lieferte keinen Hostnamen." -f $alias)
                continue
            }
            $hostName = ([string]$hostName).Trim()
            $st = if ($hostName -ceq $alias) { 'LIVE_VERIFIED' } else { 'WIDERSPRUCH' }
            Write-Befund $id $st ("{0}: Hostname '{1}'" -f $alias, $hostName)
        }
    }
}

Write-Abschnitt 'ZUSAMMENFASSUNG'
$Script:Ergebnisse | Group-Object Status | Sort-Object Count -Descending | ForEach-Object {
    Write-Host ('{0,-18} {1,4}' -f $_.Name, $_.Count) -ForegroundColor (Get-StatusFarbe $_.Name)
}
Write-Host ''
Write-Host 'Cloud-Messung 29.12.2026, 21:29–21:31 Europe/Berlin (diese Sitzung, nur GET):' -ForegroundColor Cyan
@(
    'Gateway live: Worker ai-gateway-proxy auf gateway.lana-ki.de und gateway.lana-ki.app. MCP verlangt Bearer. OAuth-Aussteller ist https://auth.lana-ki.de.'
    'webhook.lana-ki.app hat in der Zone lana-ki.app keinen DNS-Eintrag. Vorhandener Webhook: POST https://gateway.lana-ki.de/webhooks/cloudflare.'
    'Access-App auf gateway.lana-ki.de/mcp ist ein Lesezeichen. docs.lana-ki.de und auth.lana-ki.de/oauth2/authorize leiten auf Access um.'
    'hub.lana-ki.app liefert die Seite ohne Access. /health verlangt einen eigenen Bearer.'
    '*.carpu.org ist kein DNS-Eintrag. Nur carpu.org/* geht auf lana-ki-landing. app.carpu.eu lieferte HTTP 502.'
    'Kein Self-Hosted-Worker verbunden. Server, ENV und Projektstamm waren aus der Cloud nicht erreichbar.'
    'Zwei Tunnel bleiben Bestand: lana-cloud und lana-pixel-ssh. Nicht anfassen.'
) | ForEach-Object { Write-Host "  $_" }
Write-Host ''
Write-Host 'Geändert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false | production_deploy=false' -ForegroundColor Green
