# Block SSH-ZUORDNUNG · R0 · nur lesen · 21.12.2026
# Zeigt je Knoten: aus welcher Datei ssh den Alias liest, mit welchem Schlüssel sich der PC anmeldet,
# welche Projekt-Schlüssel dort freigegeben sind (nur Fingerabdrücke), von welcher Adresse die SSH-Sitzungen
# kommen, Zustand von carpu-gateway-link / lana-fleet-report / carpu-world, lauschende Ports, Spieldatenbanken
# (nur Name/Größe), ob hinter Fleet-/Agent-Namen Klarwerte stehen (nur Anzahl), unbekannte Dauerprozesse,
# und den Azure-Compute-Provider. Ändert nichts, liest keine Schlüssel und keine ENV-Werte.
# Läuft als ganzer Block oder zeilenweise eingefügt (alles steht in einem & { }).
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'BLOCKED: Bitte in PowerShell 7 ausführen.'; return }
    Set-StrictMode -Off
    $ErrorActionPreference = 'Continue'
    $Stamm  = 'C:\Carpuncle Cloud\Lana KI'
    $Knoten = @('carpuncle-cloud', 'carpuncle-server', 'carpuncle-vps', 'carpuncle-laptop')
    # Regel 21.12.2026: auf dem PC nur C:\Carpuncle Cloud\Lana KI. ssh bekommt deshalb nur die Projekt-Config und
    # die Projekt-known_hosts. $AuchStandardConfig = $true erlaubt ssh seine Standard-Config (liegt außerhalb) –
    # nur setzen, wenn du das ausdrücklich willst.
    $AuchStandardConfig = $false
    $Cfg = [IO.Path]::Combine($Stamm, '.ssh', 'config')
    $KH  = [IO.Path]::Combine($Stamm, '.ssh', 'known_hosts')
    # known_hosts-Pfad hat Leerzeichen: für OpenSSH in Anführungszeichen. Keine globale known_hosts, keine Aktualisierung
    # der known_hosts (auch nicht per IP), Hostschlüssel nur gegen die Projektdatei.
    $sshArg = if ($AuchStandardConfig) { @() } else { @('-F', $Cfg, '-o', "UserKnownHostsFile=`"$KH`"", '-o', 'GlobalKnownHostsFile=none', '-o', 'IdentitiesOnly=yes') }
    $sshArg += @('-o', 'StrictHostKeyChecking=yes', '-o', 'UpdateHostKeys=no', '-o', 'CheckHostIP=no')
    # Azure CLI liest Anmeldung und Konfiguration aus %USERPROFILE%\.azure, außer AZURE_CONFIG_DIR zeigt in den Projektordner.
    # $AuchAzure = $true nur setzen, wenn du das ausdrücklich willst.
    $AuchAzure = $false
    $StammVoll = [IO.Path]::GetFullPath($Stamm).TrimEnd('\') + '\'
    if (-not $AuchStandardConfig) {
        '  Projekt-Config: {0} ({1}) · Projekt-known_hosts: {2} ({3})' -f $Cfg, $(if (Test-Path -LiteralPath $Cfg) { 'vorhanden' } else { 'FEHLT' }), $KH, $(if (Test-Path -LiteralPath $KH) { 'vorhanden' } else { 'FEHLT' })
    }
    if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) { 'BLOCKED: ssh nicht gefunden. Nichts geprüft.'; return }

    $remote = @'
S=""; sudo -n true 2>/dev/null && S="sudo -n"
maske() { sed -E 's/((TOKEN|KEY|SECRET|PASS)[A-Za-z_]*[=:][[:space:]]*)[^[:space:];"]+/\1***/Ig; s/[A-Za-z0-9_+=-]{32,}/***/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/[E-MAIL]/g'; }
echo "HOST $(hostname) · eigene SSH-Sitzung kommt von ${SSH_CLIENT%% *}"
echo "SSH-Sitzungen je Quelladresse:"
ss -Htn state established '( sport = :22 )' 2>/dev/null | awk '{print $4}' | sed -E 's/:[0-9]+$//; s/^\[//; s/\]$//' | sort | uniq -c | sed -E 's/^ */  /'
if [ -f "$HOME/.ssh/authorized_keys" ]; then
  # Nur Fingerabdruck und Schlüsseltyp, keine Kommentare (können beliebigen Text enthalten).
  ssh-keygen -lf "$HOME/.ssh/authorized_keys" 2>/dev/null | awk '{print "AK " $2 " " $NF}'
fi
for u in carpu-gateway-link.service lana-fleet-report.service lana-fleet-report.timer carpu-world.service; do
  [ "$(systemctl show "$u" -p LoadState --value 2>/dev/null)" = loaded ] || continue
  echo "DIENST $u: $(systemctl show "$u" -p ActiveState --value)/$(systemctl show "$u" -p SubState --value) · Ergebnis $(systemctl show "$u" -p Result --value) · Neustarts $(systemctl show "$u" -p NRestarts --value) · aktiv seit $(systemctl show "$u" -p ActiveEnterTimestamp --value)"
  x=$(systemctl show "$u" -p ExecStart --value 2>/dev/null | sed -nE 's/^\{ path=([^ ;]*) ;.*/\1/p' | head -1)
  [ -n "$x" ] && echo "  Startprogramm (ohne Argumente): $x" | cut -c1-200
  wd=$(systemctl show "$u" -p WorkingDirectory --value 2>/dev/null); [ -n "$wd" ] && echo "  Arbeitsordner: $wd"
  ef=$(systemctl show "$u" -p EnvironmentFiles --value 2>/dev/null | sed -E 's/ \(ignore_errors=[a-z]+\)//g'); [ -n "$ef" ] && echo "  ENV-Dateien (nur Pfad): $ef"
  case "$u" in *.timer) echo "  zuletzt ausgelöst: $(systemctl show "$u" -p LastTriggerUSec --value)";; esac
  # Keine Logzeilen ausgeben (können Secrets enthalten): nur Zeitpunkt des letzten Eintrags und Anzahl Einträge in 24 h.
  echo "  Log: letzter Eintrag $($S journalctl -u "$u" -n 1 --no-pager -o short-iso 2>/dev/null | tail -1 | cut -d' ' -f1) · Einträge in 24 h: $($S journalctl -u "$u" --since -24h --no-pager -q 2>/dev/null | wc -l)"
done
echo "Lauschende Ports (Auswahl): $(ss -Hltn 2>/dev/null | awk '{print $4}' | grep -oE ':(8030|8031|8080|8081|8090|18080|18081|18090)$' | sort -u | tr '\n' ' ')"
wd=$(systemctl show carpu-world.service -p WorkingDirectory --value 2>/dev/null)
if [ -z "$wd" ]; then a=$(systemctl show carpu-world.service -p ExecStart --value 2>/dev/null | grep -oE '/[^ ;]+\.py' | head -1); [ -n "$a" ] && wd=$(dirname "$a"); fi
if [ -n "$wd" ] && [ -d "$wd" ]; then
  echo "Spieldatenbanken unter $wd (Name, Größe, Stand):"
  find "$wd" -maxdepth 3 -type f \( -name '*.db' -o -name '*.sqlite' -o -name '*.sqlite3' \) -printf '  %P · %s Bytes · %TY-%Tm-%Td %TH:%TM\n' 2>/dev/null | head -10
fi
rx='(FLEET_REPORT_TOKEN|AGENT_TOKEN|X-Fleet-Token|X-Agent-Token)[^A-Za-z0-9]{0,6}[A-Za-z0-9_+/=.-]{20,}'
treffer=0
for f in "$HOME/lana-fleet-agent.sh" "$HOME"/lana-fleet-agent.sh.bak* "$HOME/.bash_history" "$HOME"/.copilot/session-state/*/files/*.txt; do
  [ -f "$f" ] || continue
  n=$(grep -cE "$rx" "$f" 2>/dev/null)
  if [ "${n:-0}" -gt 0 ]; then echo "MOEGLICHER KLARWERT: $n Zeile(n) in $f"; treffer=1; fi
done
if [ -d /srv/lana-claude-runner/_sessions ]; then
  n=$($S grep -rlE "$rx" /srv/lana-claude-runner/_sessions 2>/dev/null | wc -l)
  echo "MOEGLICHER KLARWERT: $n Datei(en) unter /srv/lana-claude-runner/_sessions$([ -z "$S" ] && echo ' (ohne sudo: nur lesbare Dateien)')"
fi
[ "$treffer" = 0 ] && echo "Eigene Dateien: kein langer Wert hinter einem Fleet-/Agent-Namen gefunden."
for p in $(pgrep -f -- '-EncodedCommand' 2>/dev/null); do
  pp=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  echo "PROZESS mit -EncodedCommand: PID $p · $(ps -o user=,comm=,etime= -p "$p" 2>/dev/null | tr -s ' ') · gestartet $(ps -o lstart= -p "$p" 2>/dev/null) · Elternprozess $pp $(ps -o comm= -p "$pp" 2>/dev/null)"
done
for p in $(pgrep -f -- '--serve --socket' 2>/dev/null); do
  echo "PROZESS mit --serve --socket: PID $p · $(ps -o user=,comm=,etime= -p "$p" 2>/dev/null | tr -s ' ')"
done
echo ENDE
'@
    $code = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($remote.Replace("`r", '')))

    '=== 1 · Schlüssel im Projekt-.ssh (nur Fingerabdrücke)'
    $FP = @{}
    foreach ($ordner in (@([IO.Path]::Combine($Stamm, '.ssh')))) {
        if (-not (Test-Path -LiteralPath $ordner -PathType Container)) { '  {0}: nicht vorhanden' -f $ordner; continue }
        $pubs = @(Get-ChildItem -LiteralPath $ordner -Filter '*.pub' -File -ErrorAction SilentlyContinue)
        '  {0}: {1} .pub-Dateien' -f $ordner, $pubs.Count
        foreach ($pub in $pubs) {
            foreach ($z in @(& ssh-keygen -lf $pub.FullName 2>$null)) {
                if ("$z" -match '^\d+\s+(SHA256:\S+)') {
                    $f = $Matches[1]
                    if (-not $FP.ContainsKey($f)) { $FP[$f] = [System.Collections.Generic.List[string]]::new() }
                    if (-not $FP[$f].Contains($pub.Name)) { $FP[$f].Add($pub.Name) }
                }
            }
            if ($pub.Name -like 'ssh_host_*') {
                $privat = Join-Path $pub.DirectoryName $pub.BaseName
                if (Test-Path -LiteralPath $privat -PathType Leaf) { '  SECRET_RISK  privater Host-Schlüssel des PCs liegt hier: {0}' -f $privat }
            }
        }
    }
    foreach ($k in $FP.Keys) { if ($FP[$k].Count -gt 1) { '  DOPPELT      gleicher Schlüssel in: {0}' -f ($FP[$k] -join ', ') } }

    $Freigabe = @{}
    foreach ($h in $Knoten) {
        ''
        '=== 2 · {0}' -f $h
        $g = @(& ssh @sshArg -v -G $h 2>&1 | ForEach-Object { "$_" })
        if (-not $AuchStandardConfig) {
            # Ohne IdentityFile ergänzt OpenSSH Standardschlüssel aus dem Profil: dann nicht verbinden.
            $ids = @($g | Where-Object { $_ -match '^(identityfile|certificatefile) ' } | ForEach-Object { ($_ -split ' ', 2)[1] })
            $aussen = @($ids | Where-Object { $p = ($_ -replace '^~', $HOME) -replace '/', '\'; try { -not [IO.Path]::GetFullPath($p).StartsWith($StammVoll, [StringComparison]::OrdinalIgnoreCase) } catch { $true } })
            if ($ids.Count -eq 0 -or $aussen.Count) {
                '  NICHT AUSGEFÜHRT: wirksame Schlüsseldateien liegen (auch) außerhalb des Projektordners ({0} von {1}). IdentityFile in der Projekt-Config auf Projektpfade setzen.' -f $aussen.Count, $ids.Count
                continue
            }
        }
        $wert = { param($k) (($g | Where-Object { $_ -like "$k *" } | Select-Object -First 1) -replace "^$k ", '') }
        $gelesen = @($g | Where-Object { $_ -match 'Reading configuration data' } | ForEach-Object { $_ -replace '^.*Reading configuration data\s*', '' } | Select-Object -Unique)
        $quelle  = @($g | Where-Object { $_ -match 'line \d+: Applying options for' } | ForEach-Object { $_ -replace '^debug\d?:\s*', '' } | Select-Object -Unique)
        '  Ziel laut Konfiguration: {0}@{1}:{2}' -f (& $wert 'user'), (& $wert 'hostname'), (& $wert 'port')
        '  Gelesene Konfigurationsdateien: {0}' -f $(if ($gelesen.Count) { $gelesen -join ' | ' } else { 'keine' })
        '  Passende Host-Blöcke: {0}' -f $(if ($quelle.Count) { $quelle -join ' | ' } else { 'keiner (nur Standardwerte)' })

        $o = @(& ssh @sshArg -v -n -T -o BatchMode=yes -o ConnectTimeout=15 $h "echo $code | base64 -d | bash" 2>&1 | ForEach-Object { "$_" })
        $rc = $LASTEXITCODE
        $muster = '^(debug\d?:|OpenSSH_|Authenticated to|Transferred:|Bytes per second)'
        $dbg  = @($o | Where-Object { $_ -match $muster })
        $nutz = @($o | Where-Object { $_ -notmatch $muster })
        $akz = $dbg | Where-Object { $_ -match 'Server accepts key: ' } | Select-Object -First 1
        if ($akz -and "$akz" -match '(SHA256:\S+)') {
            $f = $Matches[1]
            '  PC meldet sich an mit: {0}' -f $(if ($FP.ContainsKey($f)) { $FP[$f] -join ', ' } else { 'Schlüssel ohne .pub im Projekt (' + $f + ')' })
        }
        $kh = $dbg | Where-Object { $_ -match 'Found key in (.+):\d+$' } | Select-Object -First 1
        if ($kh -and "$kh" -match 'Found key in (.+):\d+$') { '  Host-Schlüssel geprüft gegen: {0}' -f $Matches[1] }
        if ($rc -ne 0 -or -not ($nutz -contains 'ENDE')) { '  FEHLGESCHLAGEN (Exit {0}): {1}' -f $rc, (($nutz | Select-Object -Last 3) -join ' | '); continue }

        $ak = @($nutz | Where-Object { $_ -like 'AK *' })
        $bekannt = [System.Collections.Generic.List[string]]::new()
        $fremd   = [System.Collections.Generic.List[string]]::new()
        foreach ($z in $ak) {
            $t = $z -split ' ', 3
            if ($FP.ContainsKey($t[1])) { $bekannt.Add(($FP[$t[1]] -join '/')) } else { $fremd.Add(('{0} {1}' -f $t[1], $(if ($t.Count -ge 3) { $t[2] } else { '' })).Trim()) }
        }
        $Freigabe[$h] = @($bekannt)
        '  Freigegebene Schlüssel: {0} · davon im Projekt-.ssh vorhanden: {1}' -f $ak.Count, $bekannt.Count
        foreach ($b in $bekannt) { '    bekannt    {0}' -f $b }
        foreach ($x in $fremd)   { '    unbekannt  {0}' -f $x }
        $nutz | Where-Object { $_ -notlike 'AK *' -and $_ -ne 'ENDE' } | ForEach-Object { '  ' + $_ }
    }

    ''
    '=== 3 · Projekt-Hauptschlüssel lana_ed25519.pub freigegeben auf'
    foreach ($h in $Knoten) {
        '  {0}: {1}' -f $h, $(if (-not $Freigabe.ContainsKey($h)) { 'nicht geprüft' } elseif (@($Freigabe[$h] -match 'lana_ed25519\.pub').Count) { 'ja' } else { 'nein' })
    }

    ''
    '=== 4 · Azure'
    $azInProjekt = $env:AZURE_CONFIG_DIR -and $(try { [IO.Path]::GetFullPath($env:AZURE_CONFIG_DIR).StartsWith($StammVoll, [StringComparison]::OrdinalIgnoreCase) } catch { $false })
    if (-not ($AuchAzure -or $azInProjekt)) {
        '  NICHT AUSGEFÜHRT: az liest aus dem Benutzerprofil (Regel: nur Projektordner). $AuchAzure = $true oder AZURE_CONFIG_DIR im Projektordner setzen.'
    } elseif (Get-Command az -ErrorAction SilentlyContinue) {
        $st = az provider show -n Microsoft.Compute --query registrationState -o tsv --only-show-errors 2>$null
        '  Microsoft.Compute-Provider: {0}' -f $(if ($st) { $st } else { 'nicht lesbar (Anmeldung prüfen)' })
    } else { '  az nicht gefunden' }

    ''
    'Geändert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
