# Block SSH-CONFIG-ZEILE-6 - R0 - nur lesen - 02.01.2027
# Zeigt je Zeile der Projekt-SSH-Config nur Schlüsselwort und Art des Werts (leer, quotiert, mit Leerzeichen, Länge).
# Werte werden nur für Host (Aliasnamen) gezeigt. Keine Schlüssel, kein known_hosts-Inhalt, kein Benutzerprofil, kein Netz.
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'NICHT AUSGEFÜHRT: Bitte in PowerShell 7 einfügen.'; return }
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $Ssh = 'C:\Carpuncle Cloud\Lana KI\.ssh'
    $Cfg = Join-Path $Ssh 'config'
    $KH  = Join-Path $Ssh 'known_hosts'
    if (-not (Test-Path -LiteralPath $Cfg -PathType Leaf)) { "FEHLT: $Cfg"; return }
    $i = Get-Item -LiteralPath $Cfg -Force
    '=== 1 - Datei'
    '  {0} | {1} Byte | {2:yyyy-MM-dd HH:mm:ss} | Attribute: {3}' -f $Cfg, $i.Length, $i.LastWriteTime, $i.Attributes
    if (([int]$i.Attributes -band (0x400 -bor 0x1000 -bor 0x40000 -bor 0x400000)) -ne 0) { '  NICHT AUSGEFÜHRT: Reparse-Punkt oder Cloud-Platzhalter, nicht gelesen.'; return }
    $b = [IO.File]::ReadAllBytes($Cfg)
    $t = [Text.Encoding]::UTF8.GetString($b)
    '  UTF-8-BOM: {0} | Zeilenenden: {1} | Tabulatoren: {2} | Nicht-ASCII-Zeichen gesamt: {3}' -f ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF), $(if ($t.Contains("`r`n")) { 'CRLF' } elseif ($t.Contains("`n")) { 'LF' } else { '-' }), ([regex]::Matches($t, "`t").Count), ([regex]::Matches($t.TrimStart([char]0xFEFF), '[^\x00-\x7F]').Count)
    $k = if (Test-Path -LiteralPath $KH -PathType Leaf) { (Get-Item -LiteralPath $KH -Force) } else { $null }
    '  known_hosts: {0}' -f $(if ($k) { '{0} Byte, {1:yyyy-MM-dd HH:mm:ss}' -f $k.Length, $k.LastWriteTime } else { 'FEHLT' })

    ''
    '=== 2 - Zeilen (nur Schlüsselwort und Art des Werts)'
    $nr = 0
    foreach ($l in ($t.TrimStart([char]0xFEFF) -split "`r?`n")) {
        $nr++
        if ($l.Trim() -eq '') { '  {0,3}  (leer)' -f $nr; continue }
        if ($l.TrimStart().StartsWith('#')) { '  {0,3}  (Kommentar)' -f $nr; continue }
        $m = [regex]::Match($l, '^\s*([^\s=]+)(\s*=\s*|\s+)?(.*)$')
        $kw = $m.Groups[1].Value; $w = $m.Groups[3].Value.Trim()
        $art = if ($w -eq '' -or $w -eq '""') { 'WERT FEHLT' }
               elseif ($w -match '^"[^"]*"(\s+#.*)?$') { 'in Anführungszeichen' }
               elseif ($w -match '^[^"#\s]+(\s+#.*)?$') { 'ein Wort' }
               elseif ($w -match '"') { 'Anführungszeichen nicht paarig/gemischt' }
               else { 'mehrere Wörter, unquotiert' }
        $na = [regex]::Matches($l, '[^\x00-\x7F]').Count
        $zusatz = if ($kw -ieq 'Host') { ' -> ' + $w } else { '' }
        '  {0,3}  {1,-24} {2,-40} Länge {3,3}{4}{5}' -f $nr, $kw, $art, $w.Length, $(if ($na) { " | Nicht-ASCII $na" } else { '' }), $zusatz
    }

    ''
    '=== 3 - Was ssh selbst meldet (nur Fehlerzeilen, keine Verbindung)'
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) { '  ssh nicht gefunden'; return }
    '  ' + ((& ssh -V 2>&1) -join ' ')
    $fehler = @(& ssh -F $Cfg -G carpuncle-server 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match '(?i)line \d+|terminating|bad configuration|missing argument|garbage' })
    if ($fehler.Count) { $fehler | ForEach-Object { '  ' + ($_ -replace [regex]::Escape($Ssh), '<Projekt-.ssh>') } } else { '  Keine Fehlermeldung beim Einlesen der Config.' }

    ''
    'Geändert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
