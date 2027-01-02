# Block IMPORTER-AUSWAHL - R0 - nur lesen - 02.01.2027
# Zeigt, wie scripts\Import-LanaMemoryToD1.ps1 die Einträge für D1 auswählt: Parameter, Funktionen und die Zeilen,
# die facts/decisions lesen, filtern oder schreiben. Führt den Importer NICHT aus. Keine ENV-Datei, kein Netz.
# Zeilen mit schlüsselartigen Zeichenfolgen, Auth-Headern oder Token-Namen werden als [REDACTED] ausgegeben.
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'NICHT AUSGEFÜHRT: Bitte in PowerShell 7 einfügen.'; return }
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $Datei = 'C:\Carpuncle Cloud\Lana KI\scripts\Import-LanaMemoryToD1.ps1'
    if (-not (Test-Path -LiteralPath $Datei -PathType Leaf)) { "FEHLT: $Datei"; return }
    $i = Get-Item -LiteralPath $Datei -Force
    if (([int]$i.Attributes -band (0x400 -bor 0x1000 -bor 0x40000 -bor 0x400000)) -ne 0) { 'NICHT AUSGEFÜHRT: Reparse-Punkt oder Cloud-Platzhalter.'; return }
    $sha = (Get-FileHash -LiteralPath $Datei -Algorithm SHA256).Hash.ToLowerInvariant()
    $tok = $null; $err = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($Datei, [ref]$tok, [ref]$err)
    $zeilen = [IO.File]::ReadAllLines($Datei)
    '=== 1 - Datei'
    '  {0} | {1} Zeilen | SHA-256 {2}... | geändert {3:yyyy-MM-dd HH:mm} | Parserfehler {4}' -f $Datei, $zeilen.Count, $sha.Substring(0, 16), $i.LastWriteTime, @($err).Count
    '  Parameter: ' + $(if ($ast.ParamBlock) { ($ast.ParamBlock.Parameters | ForEach-Object { '{0}{1}' -f $_.Name.VariablePath.UserPath, $(if ($_.StaticType -eq [switch]) { '[switch]' } else { '' }) }) -join ', ' } else { '-' })
    $fn = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
    '  Funktionen: ' + $(if ($fn.Count) { ($fn | ForEach-Object { '{0} (Z. {1})' -f $_.Name, $_.Extent.StartLineNumber }) -join ', ' } else { '-' })

    ''
    '=== 2 - Zeilen zu Auswahl, Filter und Schreiben'
    $muster = '(?i)(\bfacts\b|\bdecisions\b|\bdomain\b|Where-Object|-notlike|-notmatch|-like\b|-match\b|exclude|ausschl|game|spiel|INSERT|UPDATE|DELETE|meta\b|revision|SelfTest|Apply|Force)'
    $geheim = '(?i)(authorization|bearer|x-auth|api[_-]?key|token|secret|passw|[A-Za-z0-9_\-]{32,})'
    $n = 0
    for ($z = 0; $z -lt $zeilen.Count; $z++) {
        $l = $zeilen[$z]
        if ($l -notmatch $muster -or $l.Trim().StartsWith('#')) { continue }
        $n++
        $txt = if ($l -match $geheim) { '[REDACTED: Zeile enthält Zugangsdaten-Bezug]' } else { $l.Trim() }
        if ($txt.Length -gt 170) { $txt = $txt.Substring(0, 170) + ' …' }
        '  {0,4}  {1}' -f ($z + 1), $txt
        if ($n -ge 80) { '  … (nach 80 Zeilen abgebrochen)'; break }
    }

    ''
    'Geändert: nichts | Importer nicht gestartet | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
