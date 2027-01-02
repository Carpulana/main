# Block LOKALE-GPU · R0 · nur lesen · 21.12.2026
# Prüft, ob der PC mit seiner GPU kostenlos (ohne Cloud-GPU, ohne bezahlte API) Modelle für Lana KI rechnen kann:
# GPU, Treiber, VRAM und GPU-Prozesse (nvidia-smi), lauschende Ports, RAM, freier Platz auf C: (Systemabfragen,
# lesen keine Dateien) sowie Modellserver-Programme und .gguf-Modelle NUR unter C:\Carpuncle Cloud\Lana KI.
# Regel 21.12.2026: kein Benutzerprofil, kein AppData, kein %TEMP%, keine anderen Laufwerke, keine PATH-Suche.
# env und .ssh werden bei der Dateisuche ausgelassen. Startet nichts, installiert nichts, liest keine Schlüssel.
# Läuft als ganzer Block oder zeilenweise eingefügt (alles steht in einem & { }).
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'BLOCKED: Bitte in PowerShell 7 ausführen.'; return }
    Set-StrictMode -Off
    $ErrorActionPreference = 'Continue'
    $Stamm = 'C:\Carpuncle Cloud\Lana KI'
    $Ausschluss = '(?i)\\Lana KI\\(env|\.ssh)(\\|$)'
    # C:\Carpuncle Cloud\Tools liegt außerhalb. Nur auf $true setzen, wenn du das ausdrücklich freigibst.
    $AuchTools = $false
    $Tools = 'C:\Carpuncle Cloud\Tools'

    '=== 1 · GPU'
    $smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
    if (-not $smi) { '  nvidia-smi nicht gefunden (Treiber fehlt oder nicht im PATH).' }
    else {
        $kopf = @(& nvidia-smi 2>$null) | Where-Object { $_ -match 'CUDA Version' } | Select-Object -First 1
        if ($kopf -match 'CUDA Version:\s*([\d.]+)') { '  CUDA (Treiber unterstützt bis): {0}' -f $Matches[1] }
        foreach ($z in @(& nvidia-smi --query-gpu=name,driver_version,memory.total,memory.used,utilization.gpu,temperature.gpu,power.draw --format=csv,noheader 2>$null)) {
            $t = "$z" -split ',\s*'
            '  {0} · Treiber {1} · VRAM {2} gesamt, {3} belegt · Last {4} · {5} °C · {6}' -f $t[0], $t[1], $t[2], $t[3], $t[4], $t[5], $t[6]
        }
        $apps = @(& nvidia-smi --query-compute-apps=pid,process_name,used_memory --format=csv,noheader 2>$null | Where-Object { "$_".Trim() })
        '  Rechenprozesse auf der GPU: {0}' -f $(if ($apps.Count) { ($apps | ForEach-Object { $t = "$_" -split ',\s*'; '{0} ({1}, {2})' -f [IO.Path]::GetFileName($t[1]), $t[0], $t[2] }) -join ' | ' } else { 'keine' })
    }

    ''
    '=== 2 · Modellserver-Programme im Projektordner (ohne env und .ssh)'
    # env und .ssh werden gar nicht betreten: Rekursion nur ab den übrigen Unterordnern, Stammdateien separat.
    $Wurzeln = @(Get-ChildItem -LiteralPath $Stamm -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin @('env', '.ssh') })
    $Dateien = @(Get-ChildItem -LiteralPath $Stamm -File -ErrorAction SilentlyContinue) + @($Wurzeln | ForEach-Object { Get-ChildItem -LiteralPath $_.FullName -Recurse -Depth 5 -File -ErrorAction SilentlyContinue })
    $Dateien = @($Dateien | Where-Object { $_.FullName -notmatch $Ausschluss })
    $exe = @($Dateien | Where-Object { $_.Name -in @('llama-server.exe', 'llama-cli.exe', 'ollama.exe', 'lms.exe') })
    if (-not $exe.Count) { '  keine (llama-server, llama-cli, ollama, lms) unter {0}' -f $Stamm }
    foreach ($e in $exe | Select-Object -First 8) { '  {0}' -f $e.FullName }
    if ($AuchTools) {
        foreach ($e in @(Get-ChildItem -LiteralPath $Tools -Recurse -Depth 4 -File -Include 'llama-server.exe', 'llama-cli.exe', 'ollama.exe' -ErrorAction SilentlyContinue) | Select-Object -First 8) { '  in Tools: {0}' -f $e.FullName }
    } else { '  {0}: nicht durchsucht (außerhalb des Projektordners, wartet auf deine Entscheidung)' -f $Tools }

    ''
    '=== 3 · Lauschende Ports (Modellserver typisch: 1234 LM Studio, 11434 Ollama, 8080 llama.cpp, 8188 ComfyUI)'
    if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
        $ports = 1234, 11434, 8080, 8081, 8188, 8000, 5000, 7860
        $l = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in $ports })
        if (-not $l.Count) { '  keiner dieser Ports offen' }
        foreach ($x in $l | Sort-Object LocalPort -Unique) {
            $p = Get-Process -Id $x.OwningProcess -ErrorAction SilentlyContinue
            '  {0}:{1} · {2}' -f $x.LocalAddress, $x.LocalPort, $(if ($p) { $p.ProcessName } else { 'PID ' + $x.OwningProcess })
        }
    } else { '  Get-NetTCPConnection nicht verfügbar' }

    ''
    '=== 4 · Modelldateien (nur Name und Größe)'
    $gguf = @($Dateien | Where-Object { $_.Extension -eq '.gguf' })
    if ($AuchTools) { $gguf += @(Get-ChildItem -LiteralPath $Tools -Recurse -Depth 6 -File -Filter '*.gguf' -ErrorAction SilentlyContinue) }
    if (-not $gguf.Count) { '  keine .gguf-Dateien unter {0}' -f $Stamm }
    foreach ($m in $gguf | Sort-Object Length -Descending | Select-Object -First 15) { '  {0,6:N1} GB  {1}' -f ($m.Length / 1GB), $m.FullName }

    ''
    '=== 5 · RAM und Platz'
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    if ($os) { '  RAM: {0:N1} GB gesamt, {1:N1} GB frei' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB) }
    $lw = Get-PSDrive -Name C -ErrorAction SilentlyContinue
    if ($lw) { '  Laufwerk C: {0:N0} GB frei' -f ($lw.Free / 1GB) }

    ''
    'Geändert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
