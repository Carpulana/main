#Requires -Version 7
<#
.SYNOPSIS
    Lana KI – SSH- und Sync-Befund (nur lesend, R0). Folgeprüfung zum ENV-Inventar v2 vom 20.12.2026.

.DESCRIPTION
    Anlass: Im ENV-Inventar v2 hatte die Projekt-SSH-Config nur die Aliasse carpuncle-laptop und
    github.com, und C:\Users\<Benutzer>\.ssh\config fehlte. Gleichzeitig liegen in
    env\_quarantaene-appdata-20261121\...\.ssh\ Kopien von config-Dateien (Stand 18.11.2026).
    Vermutung (nicht geprüft): Die Server-Aliasse stehen nur noch in diesen Kopien.

    Teil 1  .ssh-Ordner im Projekt: nur Dateinamen, Größe, Datum. Kein Inhalt. Das Benutzerprofil wird
            seit der Regel vom 21.12.2026 nur gelesen, wenn -BenutzerSsh ausdrücklich angegeben wird.
    Teil 2  SSH-config-Dateien im ENV-Ordner (Kopien): Host, HostName, User, Port, ProxyJump und der
            Pfad von IdentityFile. Pro Alias: in welchen Kopien, und ob die Schlüsseldatei am
            angegebenen Ort heute existiert (nur Test-Path, der Schlüssel wird nicht gelesen).
    Teil 3  Dateien mit Cloud-/Reparse-Attributen im ENV-Ordner, aufgeschlüsselt nach Ordner und Attribut.

    Liest keine Schlüssel, keine ENV-Werte, keine known_hosts-Einträge. Schreibt, verschiebt und
    überträgt nichts. Alles nach dem param-Block steht in einem Block & { ... }, damit auch ein
    zeilenweises Einfügen in die Konsole funktioniert und StrictMode nicht in der Konsole bleibt.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaSshBefund-20270101.ps1"
    Startet die Skriptdatei aus dem Repository.

.EXAMPLE
    pwsh -NoProfile -File "C:\Carpuncle Cloud\Lana KI\scripts\Get-LanaSshBefund-20270101-v2.ps1"
    Startet die vom Einfügeblock angelegte Datei.
#>
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()][string]$ProjektStamm = 'C:\Carpuncle Cloud\Lana KI',
    [string]$BenutzerSsh = ''   # Regel 21.12.2026: nur Projektordner. Benutzerprofil nur, wenn du den Pfad ausdrücklich angibst.
)

& {
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $Zaehler = [ordered]@{}

    function Write-Abschnitt([string]$Titel) {
        Write-Host ''
        Write-Host ('=' * 100) -ForegroundColor DarkGray
        Write-Host "  $Titel" -ForegroundColor Cyan
        Write-Host ('=' * 100) -ForegroundColor DarkGray
    }
    function Write-Befund([string]$Status, [string]$Text) {
        $farbe = switch ($Status) {
            'OK' { 'Green' } 'NUR LESEN' { 'Gray' } 'WIDERSPRUCH' { 'Red' } 'FEHLGESCHLAGEN' { 'Red' }
            'SECRET_RISK' { 'Magenta' } 'NICHT AUSGEFÜHRT' { 'DarkYellow' } default { 'Yellow' }
        }
        if (-not $Zaehler.Contains($Status)) { $Zaehler[$Status] = 0 }
        $Zaehler[$Status]++
        Write-Host ('{0,-17} ' -f $Status) -NoNewline -ForegroundColor $farbe
        Write-Host $Text
    }
    function Hide-Pfad([string]$Pfad) {
        # E-Mail-Adressen und Google-OAuth-Client-IDs in Pfaden maskieren, dann schlüsselartige Segmente.
        $p = [regex]::Replace($Pfad, '[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}', '[E-MAIL]')
        $p = [regex]::Replace($p, '\d{6,}-[a-z0-9]{20,}\.apps\.googleusercontent\.com', '[GOOGLE-CLIENT-ID]')
        $neu = foreach ($t in ($p -split '[\\/]')) {
            $basis = [IO.Path]::GetFileNameWithoutExtension($t)
            $b64 = $basis.Length -ge 28 -and $basis -cmatch '^[A-Za-z0-9_+=]+$' -and $basis -cmatch '[a-z]' -and $basis -cmatch '[A-Z]' -and $basis -match '[0-9]'
            $hex = $basis -match '^[0-9a-fA-F]{40,}$'
            if ($b64 -or $hex) { 'xxxxxx…[REDACTED, Länge ' + $t.Length + ']' } else { $t }
        }
        return ($neu -join '\')
    }
    function Show-Ordner([string]$Ordner) {
        if (-not (Test-Path -LiteralPath $Ordner -PathType Container)) { Write-Befund 'FEHLT' "$Ordner existiert nicht."; return }
        $d = @(Get-ChildItem -LiteralPath $Ordner -File -Force -ErrorAction SilentlyContinue | Sort-Object Name)
        Write-Befund 'NUR LESEN' ("{0}: {1} Datei(en)" -f $Ordner, $d.Count)
        foreach ($f in $d) { Write-Host ('                  {0,-40} {1,9:N0} Byte  {2:yyyy-MM-dd HH:mm}' -f (Hide-Pfad $f.Name), $f.Length, $f.LastWriteTime) }
        if (@($d | Where-Object Name -eq 'config').Count -eq 0) { Write-Befund 'FEHLT' "$Ordner\config fehlt." }
        if (@($d | Where-Object Name -eq 'known_hosts').Count -eq 0) { Write-Befund 'FEHLT' "$Ordner\known_hosts fehlt (StrictHostKeyChecking=yes schlägt dann fehl)." }
    }
    function Split-SshArgumente([string]$Text) {
        # Zerlegt den Wert einer SSH-Direktive wie OpenSSH: Leerzeichen trennen, "..." fasst zusammen,
        # ein unquotiertes # am Anfang eines Arguments beginnt einen Kommentar.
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
    function Read-SshConfig([string]$Datei) {
        # Liefert die Host-Blöcke in Dateireihenfolge oder $null, wenn die Datei nicht vollständig auswertbar ist.
        $liste = [System.Collections.Generic.List[object]]::new(); $akt = $null
        try {
            $info = Get-Item -LiteralPath $Datei -Force -ErrorAction Stop
            if (([int]$info.Attributes -band $nachladen) -ne 0) {
                Write-Befund 'NICHT AUSGEFÜHRT' 'SSH-Config ist ein Cloud-Platzhalter und wurde nicht gelesen.'
                return $null
            }
            if (([int]$info.Attributes -band 0x400) -ne 0) {
                Write-Befund 'NICHT AUSGEFÜHRT' 'SSH-Config ist ein Reparse-Punkt (Verknüpfung) und wurde nicht gelesen.'
                return $null
            }
            $zeilen = [IO.File]::ReadAllLines($Datei)
        } catch {
            Write-Befund 'NICHT AUSGEFÜHRT' 'SSH-Config konnte nicht gelesen werden.'
            return $null
        }
        foreach ($l in $zeilen) {
            $m = [regex]::Match($l, '^\s*([A-Za-z]+)(?:\s*=\s*|\s+)(.*)$')
            if (-not $m.Success) { continue }
            $k = $m.Groups[1].Value.ToLowerInvariant()
            if ($k -in 'include', 'match') {
                # Match/Include verändern, welche Angaben für einen Alias gelten. Nicht nachgebildet: Datei nicht auswerten.
                Write-Befund 'NICHT AUSGEFÜHRT' ("SSH-Config enthält {0}; Host-Angaben dieser Datei nicht ausgewertet." -f $m.Groups[1].Value)
                return $null
            }
            if ($k -notin 'host', 'hostname', 'user', 'port', 'proxyjump', 'identityfile') { continue }
            $args_ = Split-SshArgumente $m.Groups[2].Value
            if ($args_.Count -eq 0) { continue }
            if ($k -eq 'host') {
                $akt = [pscustomobject]@{ Muster = @($args_); HostName = ''; User = ''; Port = ''; ProxyJump = ''; IdentityFile = [System.Collections.Generic.List[string]]::new() }
                $liste.Add($akt)
                continue
            }
            if (-not $akt) { continue }
            $w = $args_[0]
            switch ($k) {
                'hostname' { if (-not $akt.HostName) { $akt.HostName = $w } }
                'user' { if (-not $akt.User) { $akt.User = $w } }
                'port' { if (-not $akt.Port) { $akt.Port = $w } }
                'proxyjump' { if (-not $akt.ProxyJump) { $akt.ProxyJump = $w } }
                'identityfile' { if (-not $akt.IdentityFile.Contains($w)) { $akt.IdentityFile.Add($w) } }
            }
        }
        return , $liste
    }
    function Test-HostMuster([string[]]$Muster, [string]$Alias) {
        # OpenSSH-Host-Abgleich: ein !Muster schließt aus, sonst genügt ein passendes Muster (* und ?).
        $treffer = $false
        foreach ($p in $Muster) {
            $neg = $p.StartsWith('!'); $q = if ($neg) { $p.Substring(1) } else { $p }
            $wc = [System.Management.Automation.WildcardPattern]::new([System.Management.Automation.WildcardPattern]::Escape($q).Replace('`*', '*').Replace('`?', '?'), 'IgnoreCase')
            if ($wc.IsMatch($Alias)) { if ($neg) { return $false }; $treffer = $true }
        }
        return $treffer
    }
    function Get-WirksamJeAlias($Bloecke) {
        # Je konkretem Alias die wirksamen Angaben einer Datei: passende Blöcke in Dateireihenfolge, erster Wert gewinnt,
        # IdentityFile sammelt alle Einträge (wie OpenSSH).
        $namen = [System.Collections.Generic.List[string]]::new()
        foreach ($b in $Bloecke) { foreach ($p in $b.Muster) { if ($p -notmatch '[*?!]' -and -not $namen.Contains($p)) { $namen.Add($p) } } }
        foreach ($n in $namen) {
            $e = [pscustomobject]@{ Host = $n; HostName = ''; User = ''; Port = ''; ProxyJump = ''; IdentityFile = [System.Collections.Generic.List[string]]::new() }
            foreach ($b in $Bloecke) {
                if (-not (Test-HostMuster $b.Muster $n)) { continue }
                foreach ($f in 'HostName', 'User', 'Port', 'ProxyJump') { if (-not $e.$f -and $b.$f) { $e.$f = $b.$f } }
                foreach ($i in $b.IdentityFile) { if (-not $e.IdentityFile.Contains($i)) { $e.IdentityFile.Add($i) } }
            }
            $e
        }
    }

    Write-Host ''
    Write-Host 'Lana KI – SSH- und Sync-Befund (R0, nur lesend, schreibt und überträgt nichts)' -ForegroundColor Cyan
    Write-Host ("Rechner: {0} | Zeit: {1:yyyy-MM-dd HH:mm:ss} | PowerShell {2}" -f [Environment]::MachineName, (Get-Date), $PSVersionTable.PSVersion) -ForegroundColor DarkGray

    # ---------------------------------------------------------------------------------
    Write-Abschnitt 'TEIL 1 – .ssh-Ordner (nur Dateinamen, Größe, Datum)'
    if ($BenutzerSsh) { Show-Ordner $BenutzerSsh } else { Write-Befund 'NICHT AUSGEFÜHRT' 'Benutzerprofil-.ssh nicht gelesen (Regel: nur C:\Carpuncle Cloud\Lana KI).' }
    Show-Ordner (Join-Path $ProjektStamm '.ssh')

    # ---------------------------------------------------------------------------------
    Write-Abschnitt 'TEIL 2 – SSH-config-Kopien im ENV-Ordner (Host, HostName, User, Port, ProxyJump, IdentityFile-Pfad)'
    $Flags = [ordered]@{ ReparsePoint = 0x400; Offline = 0x1000; RecallOnOpen = 0x40000; Pinned = 0x80000; Unpinned = 0x100000; RecallOnDataAccess = 0x400000 }
    $maske = 0; foreach ($v in $Flags.Values) { $maske = $maske -bor $v }
    $nachladen = 0x1000 -bor 0x40000 -bor 0x400000   # Offline, RecallOnOpen, RecallOnDataAccess: Inhalt würde aus der Cloud geholt
    $EnvPfad = Join-Path $ProjektStamm 'env'
    $Erfassung = 'vollständig'
    if (-not (Test-Path -LiteralPath $EnvPfad -PathType Container)) {
        Write-Befund 'FEHLGESCHLAGEN' "ENV-Ordner nicht gefunden: $EnvPfad"
        $alle = @(); $Erfassung = 'ENV-Ordner fehlt'
    } else {
        $EnumFehler = @()
        $alle = @(Get-ChildItem -LiteralPath $EnvPfad -File -Recurse -Force -ErrorAction SilentlyContinue -ErrorVariable EnumFehler)
        if ($EnumFehler.Count) { $Erfassung = '{0} Zugriffsfehler beim Auflisten' -f $EnumFehler.Count; Write-Befund 'FEHLGESCHLAGEN' ("ENV-Ordner nicht vollständig erfasst: {0}." -f $Erfassung) }
        # Verzeichnis-Reparse-Punkte (Verknüpfungen, Cloud-Ordner) durchläuft Get-ChildItem nicht: ihre Teilbäume fehlen
        # in $alle. Sie werden nur benannt, nicht geöffnet, und die Erfassung gilt dann als unvollständig.
        $Ordner = @(Get-Item -LiteralPath $EnvPfad -Force) + @(Get-ChildItem -LiteralPath $EnvPfad -Directory -Recurse -Force -ErrorAction SilentlyContinue)
        $reparseOrdner = @($Ordner | Where-Object { ([int]$_.Attributes -band 0x400) -ne 0 })
        if ($reparseOrdner.Count) {
            $Erfassung = '{0} Ordner als Reparse-Punkt nicht durchsucht' -f $reparseOrdner.Count
            Write-Befund 'NICHT AUSGEFÜHRT' ("ENV-Ordner nicht vollständig erfasst: {0}." -f $Erfassung)
            foreach ($o in $reparseOrdner) { Write-Host ('                  {0}' -f (Hide-Pfad ([IO.Path]::GetRelativePath($EnvPfad, $o.FullName)))) }
        }
    }
    $kopien = @($alle | Where-Object { $_.FullName -match '[\\/]\.ssh[\\/]' -and $_.Name -match '^config' } | Sort-Object LastWriteTime -Descending)
    Write-Befund 'NUR LESEN' ("{0} config-Datei(en) unter einem .ssh-Ordner im ENV-Ordner." -f $kopien.Count)

    # Schlüssel: Alias und wirksame Angaben. Groß-/Kleinschreibung zählt (User Lana ≠ User lana), daher ordinal.
    $Aliasse = [System.Collections.Specialized.OrderedDictionary]::new([StringComparer]::Ordinal)
    $kopienVollstaendig = $Erfassung -eq 'vollständig'
    foreach ($k in $kopien) {
        $rel = Hide-Pfad ([IO.Path]::GetRelativePath($EnvPfad, $k.FullName))
        $eintraege = Read-SshConfig $k.FullName
        if ($null -eq $eintraege) { $kopienVollstaendig = $false; continue }
        Write-Host ('  {0}  ({1:yyyy-MM-dd HH:mm}, {2} Host-Blöcke)' -f $rel, $k.LastWriteTime, $eintraege.Count) -ForegroundColor DarkGray
        foreach ($e in @(Get-WirksamJeAlias $eintraege)) {
            $schluessel = '{0}|{1}|{2}|{3}|{4}|{5}' -f $e.Host, $e.HostName, $e.User, $e.Port, $e.ProxyJump, ($e.IdentityFile -join ';')
            if (-not $Aliasse.Contains($schluessel)) { $Aliasse[$schluessel] = [pscustomobject]@{ E = $e; Kopien = [System.Collections.Generic.List[string]]::new() } }
            if (-not $Aliasse[$schluessel].Kopien.Contains($rel)) { $Aliasse[$schluessel].Kopien.Add($rel) }
        }
    }
    if ($Aliasse.Count -eq 0) {
        if ($kopienVollstaendig) { Write-Befund 'FEHLT' 'Keine Host-Einträge in den Kopien gefunden.' }
        else { Write-Befund 'NICHT AUSGEFÜHRT' 'Host-Einträge der Kopien nicht vollständig geprüft.' }
    } else {
        Write-Host ''
        Write-Host ('  {0,-28} {1,-26} {2,-12} {3,-5} {4,-14} {5}' -f 'Host', 'HostName', 'User', 'Port', 'ProxyJump', 'IdentityFile (Existenz heute)') -ForegroundColor DarkGray
        $stammVoll = [IO.Path]::GetFullPath($ProjektStamm).TrimEnd('\') + '\'
        foreach ($a in $Aliasse.Values) {
            $e = $a.E
            $ids = foreach ($id in $e.IdentityFile) {
                $pfad = ($id -replace '^~', $HOME -replace '%d', $HOME) -replace '/', '\'
                $imProjekt = $false
                try {
                    $voll = [IO.Path]::GetFullPath($pfad)
                    $imProjekt = $voll.StartsWith($stammVoll, [StringComparison]::OrdinalIgnoreCase)
                    $pfad = $voll
                } catch { $imProjekt = $false }
                $da = $imProjekt -and (Test-Path -LiteralPath $pfad -PathType Leaf)
                '{0} ({1})' -f (Hide-Pfad $id), $(if (-not $imProjekt) { 'außerhalb Projekt, nicht geprüft' } elseif ($da) { 'vorhanden' } else { 'FEHLT' })
            }
            $idTxt = if (@($ids).Count) { @($ids) -join ' ; ' } else { '-' }
            Write-Host ('  {0,-28} {1,-26} {2,-12} {3,-5} {4,-14} {5}' -f $e.Host, $e.HostName, $e.User, $e.Port, $e.ProxyJump, $idTxt)
            Write-Host ('  {0,-28} in: {1}' -f '', ($a.Kopien -join ', ')) -ForegroundColor DarkGray
        }
        # Je Alias die verschiedenen wirksamen Zieldefinitionen über die Kopien zählen (ordinal, case-sensitiv).
        $JeAlias = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.HashSet[string]]]::new([StringComparer]::Ordinal)
        foreach ($a in $Aliasse.Values) {
            $n = $a.E.Host
            $ziel = '{0}|{1}|{2}|{3}|{4}' -f $a.E.HostName, $a.E.User, $a.E.Port, $a.E.ProxyJump, ($a.E.IdentityFile -join ';')
            if (-not $JeAlias.ContainsKey($n)) { $JeAlias[$n] = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
            [void]$JeAlias[$n].Add($ziel)
        }
        foreach ($n in ($JeAlias.Keys | Sort-Object)) { if ($JeAlias[$n].Count -gt 1) { Write-Befund 'WIDERSPRUCH' ("Alias {0} hat in den Kopien {1} verschiedene wirksame Zieldefinitionen." -f $n, $JeAlias[$n].Count) } }
        $hostNamen = @($JeAlias.Keys)
        $projektCfg = Join-Path (Join-Path $ProjektStamm '.ssh') 'config'
        $projektHosts = @()
        $projektCfgGelesen = $true
        if (Test-Path -LiteralPath $projektCfg -PathType Leaf) {
            $projektEintraege = Read-SshConfig $projektCfg
            if ($null -eq $projektEintraege) { $projektCfgGelesen = $false }
            else { $projektHosts = @(Get-WirksamJeAlias $projektEintraege | ForEach-Object { $_.Host }) }
        }
        $nurKopie = @($hostNamen | Where-Object { $_ -cnotin $projektHosts } | Sort-Object -Unique)
        if (-not $projektCfgGelesen) { Write-Befund 'NICHT AUSGEFÜHRT' 'Aliasse konnten nicht mit der Projekt-Config verglichen werden.' }
        elseif ($nurKopie.Count) { Write-Befund 'FEHLT' ("Nur in Kopien, nicht in der Projekt-Config: {0}" -f ($nurKopie -join ', ')) }
        elseif ($kopienVollstaendig) { Write-Befund 'OK' 'Alle Aliasse der Kopien stehen auch in der Projekt-Config.' }
        else { Write-Befund 'NICHT AUSGEFÜHRT' 'Aliasse der Kopien nicht vollständig geprüft.' }
    }

    # ---------------------------------------------------------------------------------
    Write-Abschnitt 'TEIL 3 – Cloud-/Reparse-Attribute im ENV-Ordner, je Ordner'
    $betroffen = @($alle | Where-Object { ([int]$_.Attributes -band $maske) -ne 0 })
    if ($betroffen.Count -eq 0 -and $Erfassung -ne 'vollständig') {
        Write-Befund 'NICHT AUSGEFÜHRT' ("Kein Befund möglich, Erfassung unvollständig: {0}." -f $Erfassung)
    } elseif ($betroffen.Count -eq 0) {
        Write-Befund 'OK' 'Keine Datei mit Cloud-/Reparse-Attribut.'
    } else {
        Write-Befund 'SECRET_RISK' ("{0} Dateien mit Cloud-/Reparse-Attribut." -f $betroffen.Count)
        $gruppen = $betroffen | Group-Object {
            $seg = [IO.Path]::GetRelativePath($EnvPfad, $_.FullName) -split '[\\/]'
            if ($seg.Count -ge 3) { $seg[0] + '\' + $seg[1] } elseif ($seg.Count -eq 2) { $seg[0] } else { '(oberste Ebene)' }
        } | Sort-Object Count -Descending
        foreach ($g in $gruppen) {
            $teile = foreach ($n in $Flags.Keys) {
                $c = @($g.Group | Where-Object { ([int]$_.Attributes -band $Flags[$n]) -ne 0 }).Count
                if ($c) { "$n $c" }
            }
            $cross = @($g.Group | Where-Object { $_.FullName -match '[\\/]CrossDevice[\\/]' }).Count
            Write-Host ('  {0,-60} {1,5}  {2}{3}' -f (Hide-Pfad $g.Name), $g.Count, ($teile -join ' | '), $(if ($cross) { " | davon CrossDevice $cross" } else { '' }))
        }
        Write-Host '  Hinweis: RecallOnDataAccess/Offline bedeutet, dass der Inhalt erst beim Lesen nachgeladen wird (Cloud-Platzhalter).' -ForegroundColor DarkGray
    }

    # ---------------------------------------------------------------------------------
    Write-Abschnitt 'ZUSAMMENFASSUNG'
    foreach ($k in $Zaehler.Keys) { Write-Host ('  {0,-17} {1}' -f $k, $Zaehler[$k]) }
    Write-Host ''
    Write-Host 'Geändert: nichts | Geprüft: .ssh-Ordner (Namen), SSH-config-Kopien im ENV-Ordner, Cloud-/Reparse-Attribute' -ForegroundColor DarkGray
    Write-Host 'status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false | secrets_transferred=false' -ForegroundColor Green
}
