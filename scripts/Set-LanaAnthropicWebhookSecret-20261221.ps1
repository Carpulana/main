# Block WEBHOOK-SECRET · R3 (Secret speichern) · Standard: DryRun · 21.12.2026
# Speichert das Signatur-Secret des Anthropic-Webhooks als ANTHROPIC_WEBHOOK_SIGNING_SECRET in env\anthropic.env.
# DryRun (Standard): prüft nur Namen, zeigt Ziel, Sicherung und Aktion. Ändert nichts, fragt kein Secret ab.
# Apply ($Ausfuehren = $true): verdeckte Eingabe (zweimal), Sicherung nach env\backup, Eintrag anhängen,
# Readback per SHA-256 im Arbeitsspeicher, bei Fehler automatische Rücksicherung. Das Secret wird nie
# angezeigt, nicht protokolliert und landet nicht im PowerShell-Verlauf (Read-Host wird nicht gespeichert).
# Läuft als ganzer Block oder zeilenweise eingefügt (alles steht in einem & { }).
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'BLOCKED: Bitte in PowerShell 7 ausführen.'; return }
    Set-StrictMode -Off
    $ErrorActionPreference = 'Stop'

    $WorkId               = 'LANA-20261221-001'
    $Ausfuehren           = $false   # $true = speichern. Das ist deine Einzelfreigabe für genau diese Aktion.
    $Ueberschreiben       = $false   # $true = vorhandenen Eintrag gleichen Namens ersetzen (sonst Abbruch)
    $ZwischenablageLeeren = $true    # nach erfolgreichem Speichern die Zwischenablage leeren
    $Name   = 'ANTHROPIC_WEBHOOK_SIGNING_SECRET'
    $EnvDir = 'C:\Carpuncle Cloud\Lana KI\env'
    $Datei  = [IO.Path]::Combine($EnvDir, 'anthropic.env')
    $BakDir = [IO.Path]::Combine($EnvDir, 'backup')
    $Muster = '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$'

    $namen = {
        param($pfad)
        $liste = [System.Collections.Generic.List[object]]::new()
        $nr = 0
        foreach ($l in [IO.File]::ReadAllLines($pfad)) {
            $nr++
            $m = [regex]::Match($l, $Muster)
            if ($m.Success) { $liste.Add([pscustomobject]@{ Name = $m.Groups[1].Value; Zeile = $nr }) }
        }
        , $liste
    }
    $sha = { param([string]$s) [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($s))) }

    '=== 1 · Ist-Zustand (nur Namen)'
    if (-not (Test-Path -LiteralPath $EnvDir -PathType Container)) { 'BLOCKED: ENV-Ordner fehlt: {0}. Nichts geändert.' -f $EnvDir; return }
    if (-not (Test-Path -LiteralPath $Datei -PathType Leaf)) { 'BLOCKED: {0} fehlt. Wird nicht neu angelegt. Nichts geändert.' -f $Datei; return }
    # Vor jedem Lesen: keine Reparse-Punkte und keine Cloud-Platzhalter (Offline, RecallOnOpen, RecallOnDataAccess),
    # sonst würde das Öffnen Inhalte nachladen oder einer Verknüpfung folgen. Dann auch kein Apply.
    $gesperrt = 0x400 -bor 0x1000 -bor 0x40000 -bor 0x400000
    $envDateien = @(Get-ChildItem -LiteralPath $EnvDir -Filter '*.env' -File -Force)
    $unsicher = @(@(Get-Item -LiteralPath $EnvDir -Force) + $envDateien | Where-Object { ([int]$_.Attributes -band $gesperrt) -ne 0 })
    if ($unsicher.Count) {
        'BLOCKED: {0} Eintrag/Einträge im ENV-Ordner sind Reparse-Punkt oder Cloud-Platzhalter, nichts gelesen, nichts geändert: {1}' -f $unsicher.Count, (($unsicher | ForEach-Object { $_.Name }) -join ', ')
        return
    }
    $vorher = & $namen $Datei
    $treffer = @($vorher | Where-Object { $_.Name -eq $Name })
    '  {0}: {1} Variablen, zuletzt geändert {2:yyyy-MM-dd HH:mm}' -f $Datei, $vorher.Count, (Get-Item -LiteralPath $Datei).LastWriteTime
    '  {0} vorhanden: {1}' -f $Name, $(if ($treffer.Count) { 'ja, Zeile ' + (($treffer | ForEach-Object { $_.Zeile }) -join ', ') } else { 'nein' })
    $verwandt = foreach ($d in $envDateien) {
        foreach ($v in (& $namen $d.FullName)) {
            if ($v.Name -match '(?i)webhook|signing' -and ($v.Name -match '(?i)anthropic|claude|signing' -or $d.Name -match '(?i)anthropic|claude')) { '{0} ({1})' -f $v.Name, $d.Name }
        }
    }
    '  Verwandte Namen in env\*.env: {0}' -f $(if ($verwandt) { ($verwandt | Sort-Object -Unique) -join ', ' } else { 'keine' })

    '=== 2 · Plan'
    $aktion = if ($treffer.Count -eq 0) { 'anhängen' } elseif ($treffer.Count -gt 1) { 'ABBRUCH: Name mehrfach vorhanden' } elseif ($Ueberschreiben) { 'Zeile ' + $treffer[0].Zeile + ' ersetzen' } else { 'ABBRUCH: Name schon vorhanden ($Ueberschreiben = $false)' }
    $bak = [IO.Path]::Combine($BakDir, ('anthropic.env.{0:yyyyMMdd-HHmmss}.bak' -f (Get-Date)))
    '  Work-ID:   {0}' -f $WorkId
    '  Ziel:      {0}' -f $Datei
    '  Name:      {0}' -f $Name
    '  Aktion:    {0}' -f $aktion
    '  Sicherung: {0}' -f $bak
    '  Rücksetzweg: Copy-Item -LiteralPath "{0}" -Destination "{1}" -Force' -f $bak, $Datei

    if (-not $Ausfuehren) { ''; 'DRYRUN: nichts geändert, kein Secret abgefragt. Zum Speichern oben $Ausfuehren = $true setzen und den Block erneut einfügen.'; return }
    if ($WorkId -notmatch '^LANA-\d{8}-\d{3}$') { 'BLOCKED: Work-ID fehlt (Format LANA-JJJJMMTT-NNN). Nichts geändert.'; return }
    if ($aktion -like 'ABBRUCH*') { 'BLOCKED: {0}. Nichts geändert.' -f $aktion; return }

    '=== 3 · Eingabe (bleibt unsichtbar)'
    $s1 = Read-Host -AsSecureString 'Signatur-Secret einfügen'
    $s2 = Read-Host -AsSecureString 'Zur Kontrolle noch einmal einfügen'
    $p1 = [System.Net.NetworkCredential]::new('', $s1).Password
    $p2 = [System.Net.NetworkCredential]::new('', $s2).Password
    $s1.Dispose(); $s2.Dispose()
    try {
        $p1 = $p1.Trim(); $p2 = $p2.Trim()
        if ($p1 -cne $p2) { 'FEHLGESCHLAGEN: Die beiden Eingaben sind verschieden. Nichts geändert.'; return }
        if ($p1.Length -lt 16) { 'FEHLGESCHLAGEN: Eingabe leer oder zu kurz. Nichts geändert.'; return }
        if ($p1 -notmatch '^[A-Za-z0-9_+/=.:-]+$') { 'FEHLGESCHLAGEN: Eingabe enthält Leer- oder Sonderzeichen, die in einer .env Probleme machen. Nichts geändert.'; return }
        $soll = & $sha $p1

        '=== 4 · Sicherung'
        if (-not (Test-Path -LiteralPath $BakDir -PathType Container)) { New-Item -ItemType Directory -Path $BakDir | Out-Null }
        Copy-Item -LiteralPath $Datei -Destination $bak
        if ((Get-FileHash -LiteralPath $Datei).Hash -ne (Get-FileHash -LiteralPath $bak).Hash) { 'FEHLGESCHLAGEN: Sicherung weicht ab. Nichts geändert.'; return }
        '  OK  Sicherung angelegt und identisch.'

        '=== 5 · Schreiben'
        $bytes = [IO.File]::ReadAllBytes($Datei)
        $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        if ($bytes.Length -ge 2 -and (($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF))) { 'FEHLGESCHLAGEN: Datei ist UTF-16 codiert, nur UTF-8 wird unterstützt. Nichts geändert.'; return }
        try { $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes, $(if ($bom) { 3 } else { 0 }), $bytes.Length - $(if ($bom) { 3 } else { 0 })) }
        catch { 'FEHLGESCHLAGEN: Datei ist kein gültiges UTF-8 (z. B. ANSI). Nichts geändert, damit andere Werte nicht verfälscht werden.'; return }
        $nl = if ($text.Contains("`r`n")) { "`r`n" } elseif ($text.Contains("`n")) { "`n" } else { "`r`n" }
        $zeile = '{0}={1}' -f $Name, $p1
        if ($treffer.Count -eq 1) {
            $teile = [regex]::Split($text, '\r?\n')
            $teile[$treffer[0].Zeile - 1] = $zeile
            $neu = $teile -join $nl
        } else {
            $neu = $text
            if ($neu.Length -gt 0 -and -not $neu.EndsWith("`n")) { $neu += $nl }
            $neu += $zeile + $nl
        }
        $ok = $true
        try {
        [IO.File]::WriteAllText($Datei, $neu, [Text.UTF8Encoding]::new($bom))
        $neu = $null; $zeile = $null; $text = $null

        '=== 6 · Readback'
        $nachher = & $namen $Datei
        $neuTreffer = @($nachher | Where-Object { $_.Name -eq $Name })
        if ($neuTreffer.Count -ne 1) { $ok = $false; '  FEHLGESCHLAGEN  {0} steht {1}-mal in der Datei.' -f $Name, $neuTreffer.Count }
        else {
            $l = [IO.File]::ReadAllLines($Datei)[$neuTreffer[0].Zeile - 1]
            $v = [regex]::Match($l, $Muster).Groups[2].Value; $l = $null
            if ((& $sha $v) -ne $soll) { $ok = $false; '  FEHLGESCHLAGEN  Gespeicherter Wert stimmt nicht mit der Eingabe überein.' }
            else { '  OK  {0} gespeichert, Wert stimmt mit der Eingabe überein (SHA-256-Vergleich, nicht angezeigt).' -f $Name }
            $v = $null
        }
        $alt = @($vorher | ForEach-Object { $_.Name } | Where-Object { $_ -ne $Name } | Sort-Object)
        $rest = @($nachher | ForEach-Object { $_.Name } | Where-Object { $_ -ne $Name } | Sort-Object)
        if (($alt -join ',') -ne ($rest -join ',')) { $ok = $false; '  FEHLGESCHLAGEN  Andere Variablen haben sich verändert.' }
        else { '  OK  Übrige {0} Variablen unverändert vorhanden.' -f $rest.Count }
        } catch {
            $ok = $false
            '  FEHLGESCHLAGEN  Fehler beim Schreiben oder Readback ({0}).' -f $_.Exception.GetType().Name
        }

        if (-not $ok) {
            Copy-Item -LiteralPath $bak -Destination $Datei -Force
            '  Rücksicherung ausgeführt: {0}' -f $(if ((Get-FileHash -LiteralPath $Datei).Hash -eq (Get-FileHash -LiteralPath $bak).Hash) { 'OK, Datei wie vorher' } else { 'FEHLGESCHLAGEN, bitte melden' })
            return
        }
        if ($ZwischenablageLeeren) {
            try { Set-Clipboard -Value ' '; '  OK  Zwischenablage geleert. Den Verlauf (Win+V) leerst du dort selbst.' } catch { '  HINWEIS  Zwischenablage nicht geleert.' }
        }
        ''
        'Geändert: {0} (Variable {1}) | Sicherung: {2} | Work-ID {3}' -f $Datei, $Name, $bak, $WorkId
        'status=R3_APPLIED | changes_applied=true | remote_changes_applied=false | secrets_printed=false | secrets_transferred=false'
    } finally {
        $p1 = $null; $p2 = $null
    }
}
