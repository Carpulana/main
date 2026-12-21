# Block LOKALE-GPU · R0 · nur lesen · 21.12.2026
# Prüft, ob der PC mit seiner GPU kostenlos (ohne Cloud-GPU, ohne bezahlte API) Modelle für Lana KI rechnen kann:
# GPU, Treiber, VRAM, laufende GPU-Prozesse, vorhandene lokale Modellserver (llama.cpp, LM Studio, Ollama,
# ComfyUI), lauschende Ports, vorhandene Modelldateien (nur Name und Größe), RAM und freier Platz.
# Startet nichts, installiert nichts, liest keine ENV-Dateien und keine Schlüssel.
# Läuft als ganzer Block oder zeilenweise eingefügt (alles steht in einem & { }).
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'BLOCKED: Bitte in PowerShell 7 ausführen.'; return }
    Set-StrictMode -Off
    $ErrorActionPreference = 'Continue'
    $Tools = 'C:\Carpuncle Cloud\Tools'
    $Stamm = 'C:\Carpuncle Cloud\Lana KI'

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
    '=== 2 · Lokale Modellserver (installiert?)'
    foreach ($c in 'llama-server', 'ollama', 'lms', 'python', 'nvcc') {
        $g = Get-Command $c -ErrorAction SilentlyContinue | Select-Object -First 1
        '  {0,-13} {1}' -f $c, $(if ($g) { $g.Source } else { 'nicht im PATH' })
    }
    $orte = @(
        [IO.Path]::Combine($env:LOCALAPPDATA, 'Programs', 'LM Studio'),
        [IO.Path]::Combine($HOME, '.lmstudio'),
        [IO.Path]::Combine($HOME, '.ollama'),
        [IO.Path]::Combine($env:LOCALAPPDATA, 'Programs', 'Ollama')
    ) | Where-Object { $_ }
    foreach ($o in $orte) { if (Test-Path -LiteralPath $o) { '  vorhanden: {0}' -f $o } }
    if (Test-Path -LiteralPath $Tools -PathType Container) {
        $exe = @(Get-ChildItem -LiteralPath $Tools -Recurse -Depth 4 -File -Include 'llama-server.exe', 'llama-cli.exe', 'ollama.exe', 'main.py' -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne 'main.py' -or $_.DirectoryName -match '(?i)comfy' })
        foreach ($e in $exe | Select-Object -First 8) { '  in Tools: {0}' -f $e.FullName }
    } else { '  {0}: nicht vorhanden' -f $Tools }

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
    $suche = @([IO.Path]::Combine($HOME, '.lmstudio', 'models'), [IO.Path]::Combine($HOME, '.cache', 'lm-studio', 'models'), $Tools, [IO.Path]::Combine($Stamm, 'models')) | Where-Object { Test-Path -LiteralPath $_ -PathType Container }
    $gguf = @(foreach ($s in $suche) { Get-ChildItem -LiteralPath $s -Recurse -Depth 6 -File -Filter '*.gguf' -ErrorAction SilentlyContinue })
    if (-not $gguf.Count) { '  keine .gguf-Dateien in: {0}' -f $(if ($suche) { $suche -join ', ' } else { '(keiner der Suchorte vorhanden)' }) }
    foreach ($m in $gguf | Sort-Object Length -Descending | Select-Object -First 15) { '  {0,6:N1} GB  {1}' -f ($m.Length / 1GB), $m.FullName }
    $oll = [IO.Path]::Combine($HOME, '.ollama', 'models', 'blobs')
    if (Test-Path -LiteralPath $oll) { '  Ollama-Modelle gesamt: {0:N1} GB' -f ((Get-ChildItem -LiteralPath $oll -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1GB) }

    ''
    '=== 5 · RAM und Platz'
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    if ($os) { '  RAM: {0:N1} GB gesamt, {1:N1} GB frei' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB) }
    $lw = Get-PSDrive -Name C -ErrorAction SilentlyContinue
    if ($lw) { '  Laufwerk C: {0:N0} GB frei' -f ($lw.Free / 1GB) }

    ''
    'Geändert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
