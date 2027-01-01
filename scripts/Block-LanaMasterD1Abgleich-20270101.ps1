# Block MASTER-D1-ABGLEICH - R0 - nur lesen - 01.01.2027
# Liest nur config\lana-master-state.json im Projektordner. Keine ENV-Datei, kein Netz, kein Benutzerprofil, kein %TEMP%.
# Die D1-Seite (lana-memory, Rev 93) ist eingebettet: 121 Alt-IDs aus revision=58 und SHA-256-Kurzhashes der 121 F-Fakten,
# am 01.01.2027 per Cloudflare-API (nur SELECT) gelesen. Ausgegeben werden nur IDs, Zaehlungen und Hash-Vergleiche, keine Texte.
& {
    if ($PSVersionTable.PSVersion.Major -lt 7) { 'NICHT AUSGEFUEHRT: Bitte in PowerShell 7 einfuegen.'; return }
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $Datei = 'C:\Carpuncle Cloud\Lana KI\config\lana-master-state.json'
    if (-not (Test-Path -LiteralPath $Datei -PathType Leaf)) { "FEHLGESCHLAGEN: $Datei fehlt."; return }

    $AltIds = '4887b41d-8a29-4ec1-b19c-8fe0a4038735,C-CARPU86DE-20261107,C-CF-ACCOUNTS,C-DESKTOP-COMMANDER-RELAY,C-GATEWAY-EXISTENZ,C-GCP-ORG-KONTROLLE,C-GCP-PRIMARY,C-GEMINI-SPLIT,C-GITHUB-ORG,C-HOSTNAME,C-LAPTOP-TUNNEL,C-LLAMA-RUNTIME-20261107,C-LMSTUDIO,C-MEMORY-ORDNER,C-MODELS,C-SECRETS-AGENT365,C-STORES,C-TENANT-DRITTER,C-TENANT-IDS,C-TUNNEL-VORGABE,P-AGENT365-VORAUSSETZUNG,P-AGENTS-DRIFT,P-AGENTS-FREMDTEXT-20261114,P-AI-EVIDENCE,P-ALTSTAND-KI,P-ALTSTAND-PLATTFORMTEXTE,P-ALTSTAND-SKILLS,P-AWS-UNVOLLSTAENDIG,P-AWS-ZUGANG,P-CHAT-CODE-VERLUST,P-CLAUDE-STAMM,P-DNS-INSIGHTS-20261101,P-DOPPEL-KONSOLIDIERUNG,P-ENTRA-PNP-APP-20261107,P-ENV-DUBLETTEN,P-ENV-MISC-SAMMELSURIUM,P-ENV-READONLY,P-ENV-SYNC-RISIKO,P-FESTER-STATUS,P-FREMDBESTAND-SKILLS,P-GATEWAY,P-GATEWAY-DNS-20261106,P-GATEWAY-GELOESCHT-20261105,P-GCHAT-GITHUB-REPOS,P-GCHAT-WEBHOOK-401,P-GCP-ORG-FALSCHES-KONTO,P-GEMINI-API,P-GEMINI-KEY-20261106,P-GITLAB-EXTERN-GETEILT,P-GITLAB-OEFFENTLICH-20261106,P-HANDBUCH-STRUKTUR-20261106,P-IMPORTER,P-KONSOLIDIERUNG-TEILLAUF,P-KONTEN-REGISTER,P-LANA-LOCAL-RUNTIME-UNVERIFIED,P-LANA-ZENTRALE-UMSETZUNG,P-LAPTOP-DRIFT-20261106,P-LOGIN,P-MASTER-CONFLICT-20261104,P-NODE-MODULES-STAMM,P-NPM-WRANGLER,P-OFFENER-CLAIM-CODEX,P-PATCH-SKRIPT-NEEDS-TEST,P-PIXEL,P-PLUGIN,P-REMOTE-BOM-20261106,P-SCRIPT-VARIANTS,P-SECRET-SAMMELDATEIEN-20261111,P-SECRETS,P-SECRETS-GOOGLE-DOC-20261106,P-SKILL-PROJECT-ASSISTANT-ALTSTAND,P-SKILLS-READONLY,P-TAGSKRIPT-20261106,P-WEBDAV,P-WEBHOOK-ORIGIN,PLAN-CALLBACK,PLAN-FILES,PLAN-FLEET-DIRECT,PLAN-GATEWAY-NEUBAU,PLAN-GITHUB-ENTERPRISE,PLAN-GOOGLE,PLAN-IDENTITY,PLAN-M365-FEDERATED-CONNECTOR,PLAN-PLATFORMS,PLAN-PLUGIN-033,PLAN-S6-MODELLPILOT,PLAN-SKILL-KONSOLIDIERUNG,PLAN-SOURCES,PLAN-WIF,R-CHAT-AUSWERTUNG,R-CLOSE,R-CONTEXT,R-DOKUMENTE-GAME-CLOUD,R-DOMAIN,R-ENV-SYNC-FRITZBOX,R-GITHUB-TRENNUNG,R-KEINE-TUNNEL,R-KORREKTUR-ALTINFO,R-LANA-ZENTRALE,R-LAPTOP-LOCAL-ROOT,R-NAMING,R-NO-VENV,R-PASSKEY-SECRETMANAGER,R-PATHS,R-PC-OPTIONAL,R-PRIVATE,R-SECRETS-ENV-ONLY,R-TERMINAL,R-TOOLS,R-WERKZEUG-SPRACHE,R-WERKZEUGE,R-WORK,SRC-ARCHITEKTUR-V13,SRC-CHAT,SRC-CLAIM,SRC-CLAUDE-ZUSAMMENFASSUNGEN-20261115,SRC-EXTERNAL-20261104-MEMORY-md,SRC-EXTERNAL-20261104-README-md,SRC-LAPTOP-MAINTENANCE-20261104,SRC-PAGES-ENV-20261030,SRC-REGISTER' -split ','
    $D1 = @{}
    foreach ($p in ('F-ACCESS-CLAIMS-HAERTUNG-20261127=e86430180e62924e;F-ACCESS-OAUTH2-AUTHORIZE-20261127=439efa9875ad821b;F-ACP-ABLAGE=493032a86be4e3db;F-AGENT-TOKEN-ROTIERT-20261127=e3774356769dddaf;F-AGENT365-PLATTFORMEN=87201ba8f1518e92;F-AI-GATEWAY-OAUTH-DISCOVERY-FIX-20261129=2e2d39842cb6562d;F-AI-GATEWAY-PROXY-ROUTING-20261127=16c4fbc3e35f85ff;F-ALTDOKUMENTE-WERTVOLL-20261127=5525ef81063032a7;F-ANTHROPIC-DNS-20261129=b591b30fd18fee98;F-ANTHROPIC-DOMAINPROOF-20261129=b7d67ab7ba7257cd;F-ARIA-APARTMENT-3D-PREVIEW-20261130=88213fda40d58093;F-ARIA-PERSONA-WORLDEVENTS-20261127=9106b7566c1d9c8d;F-AZURE-FOUNDRY-MODEL-ROUTER-LIVE-20261127=c69aa911275973c5;F-AZURE-ROLLEN-20261106=cc3fdec8b7e93180;F-AZURE-VERTEX-ROUTER-BUDGETS-20261129=35618d636e1fc70d;F-B7-RELEASE-URSACHE-20261106=38e103f6fb96acb2;F-BEFUNDE-BEHOBEN-20261201=82e6a2b291bfa273;F-BITWARDEN-SSO-KONFIG-20261105=e67dc4ef80d45937;F-CARPUNCLE-FLEET-BESTAND-20261127=32685f24c9b2fec4;F-CARPUNCLE-M365-TESTGERAET-20261129=a26dbed8d0c29f4f;F-CF-ACCESS-POLICIES=390b7a3479e442b2;F-CF-AI-GATEWAY-ROUTING-LEER=acbe15ac5f861d39;F-CF-BUILDS-GITHUB=90ac563c33c50a58;F-CF-TOKEN-LUECKEN=e652bd1a8cf068a2;F-CF-TOKEN-TYP=5f4584e50dcaa786;F-CF-WORKERS-NULL-20261101=94304eb2bcfe517f;F-CLAUDE-JSON-STALE-TOKEN-ENTFERNT-20261127=96d125521a3d0406;F-CLAUDE-KONFIG-20261115=6286c57310ab3b6b;F-CODEX-CLAIM-20261107=6158c55d39216b70;F-COPILOT-ZIP-20261106=f820e6e3c14bf89f;F-D1-IMPORT-SCRIPT-REPARIERT-20261126=882fa146c80d392f;F-D1-LISTEN-ENDPUNKT-ANZEIGEFEHLER-20261126=62f6769cfeed47da;F-D1-SINGLE-WRITER-ABGENOMMEN-20261127=9240effbccb5ab4c;F-D1-TIMETRAVEL-PFAD-20261126=4ece38039a3e502f;F-DATEIKONSOLIDIERUNG-AUTOMATISCH-20261127=82a83618148b440c;F-DOC-CONTROL=cc88154d44d5d942;F-E5-SKRIPT-LEER-20261106=52af9d46fdb63531;F-ENTRA=0048af1868ec2c51;F-ENV=850f22a5c5856a27;F-ENV-CLEANUP-20261106=9a4aa999327bf91e;F-ENV-GEWINNER-20261106=a6396842736b86fe;F-ENV-PROVIDER-VOLLSTAENDIG=1704c0828d2bdee3;F-FLEET-ARBITER-SPLITBRAINFREI-20261127=530f03cff9d3aa91;F-FLEET-STATUS-MONITORING-20261127=1d5379d57fd5f8cb;F-GATEWAY-DNS-FEHLT=75559cac4177e7f5;F-GCP=066761acc342ffd2;F-GCP-AKTIVES-KONTO-20261106=a25a9d0e09cdbef7;F-GCP-ORG-IAM-20261106=55aee16831426b7b;F-GCP-PROJEKT-20261106=89ec5072073cd725;F-GCP-PROJEKTE-20261107=e986cd693ba4a688;F-GCP-ROLLEN-20261107=e5ea89227d729a47;F-GGUF-INVENTORY-20261105=d1f99c0f0962ca24;F-GITHUB-AKTIV=7940629769fabee5;F-GITHUB-ENTERPRISE-FEHLT=6373f074f1e624d2;F-GITHUB-KONTO-ART=107fe1a21b77b5d2;F-GITHUB-ORG-20261104=d97228dac4b158be;F-GITHUB-SICHERHEIT-AKTIV=f48395be4ed21dfe;F-GITHUB-SPIEGEL=d1207bb3c3ffd7d5;F-GITHUB-TOKEN-ART=4caf53e359b89d8c;F-GITHUB-WORKER=bed046b96c095fc1;F-GITLAB-WORKERS-LIVE-CAPTURE-20261129=867ebef7856ad6c8;F-HOSTNAME-20261104=75987cc0f5a03afe;F-HUGGINGFACE-PRO-AKTIV-20261129=099729dc2bdeab7f;F-KI-ANBIETER-INVENTAR-20261127=0dfa15f96982c65e;F-KI-PROVIDER-INTEGRIERT-20261127=082fefa9871e496d;F-KONTEN-THOMAS-20261107=e17e2e21ad6a9912;F-LANA-AI-ROUTER-20261127=d144676130ed0ec5;F-LANA-APP=007c02bc915d6d77;F-LANA-APP-HF-MCP-READBACK-20261129=42841f546cd34a64;F-LANA-CORE-FLEET-PORTIERT-20261127=a48550b9d985dd07;F-LANA-KI-EXE-NICHT-BESTAETIGT-20261129=e456aa9ff2634497;F-LANA-MEMORY-RESOURCE-MISMATCH-20261127=cb927487f5910fc5;F-LANA-MEMORY-WORKER-20261126=ed89e143f70e952f;F-LAPTOP-INVENTAR-20261106=705ef9f20b5c4f59;F-LAPTOP-MASTER-STATE-STALE-20261126=ad4b8c6597db32e2;F-LAPTOP-P2-CHECK-20261126=5d824c74e7e2dabf;F-LAPTOP-ROOT-20261104=4ee6928137cfebc7;F-LAPTOP-STORAGE-20261104=a728f2e34879e0b7;F-LAPTOP-UPDATES-20261104=aa6c1b8bd6e67ffa;F-LDCONFIG=85fb520f66e2e655;F-LINUX-ROOT-20261106=e143cf510ca4e38d;F-M365-CONNECTOR-OBERFLAECHEN=6b259d1ea71c231a;F-M365-CONNECTOR-VORAUSSETZUNGEN=a181b314b5da5c89;F-MASTER-LAYOUT-RESTORE-20261115=a1ae91ec7d62e78c;F-MASTER-RECONCILIATION-20261104=e592bbd92ad6da3c;F-MASTER-STRUKTUR=01b62cbe5440afa6;F-MASTER-SYNC=f4abaea5155f9892;F-MCP-AUTH-VERVOLLSTAENDIGT-UNDEPLOYED-20261126=53eb3a8b28e9be5c;F-MCP-LIVE-AUTH-VERIFIZIERT-20261127=4f5ebf8b0eb6411e;F-MCP-RESOURCE-MISMATCH-BUGFIX-VORBEREITET-20261126=e050267c70aba2ba;F-MCP-TOOLS-REGISTRIERT-20261127=9ac4b9ce0e1380b7;F-MCP-WORKER-VERSION-MISMATCH-20261126=89669fc3c8fdf885;F-PC-GPU-20261105=e350ff6fd1dcbfd9;F-PC-RAM-20261115=a16cbff30292f318;F-PERMISSIONS=5d8e47c42bb8c21a;F-PLATTFORMTEXT=0bab4839afbad66c;F-PLUGIN-MARKTPLATZ-20261104=87e36696f43528f3;F-POWERPLATFORM-AUDIT-20261106=1e28d574578f9a16;F-POWERPLATFORM-SKRIPT-20261106=0213f03035080541;F-QWEN3-8B-HASH-20261107=1a71facf8f482d98;F-REPO-WIF=155e90d445d698c7;F-ROUTER-ANBIETERBUDGETS-20261127=16a5df66e46fc8d0;F-ROUTER-CONCURRENCY-DO-20261127=67d9e1735952ee8d;F-ROUTER-KOSTENKONTROLLE-LEDGER-20261127=a84e97f507b60209;F-SECRET-AGGREGATE-ENTSORGT-20261115=4c2cdbc40bf02ea3;F-SERVICE-BINDING-RPC-ARITY-BUG-20261127=7702618bf11f5559;F-SHADOWDRIVE=0e3b50a571355598;F-SKILL-STAND=a49d2ed0795bf32c;F-SKILLS-BESTAND=a1a9550e7ddefd9c;F-SSH=36dd303e93067657;F-SSH-LAPTOP-INCLUDE-FIX-20261126=335473ba02d3812e;F-SSH-MESH-STAND=e8399f86d204aebf;F-SSH-RETURN-PATHS-20261104=de7eae56547b9f1b;F-STACK-PC-LAPTOP-UNABHAENGIG-20261127=925c86674b548d95;F-STAMM-GUARD=af873b5f710bc6a0;F-TENANT-IDENTITAET-20261106=17aa4af677de14d7;F-TERMINAL=79af11410125c8fe;F-TOOLS=12c93b88795269dc;F-VIRTUALWORLD-GAME-MEMORY-TOOLS-20261127=b42a7059d4487588;F-WORKERSDEV-BYPASS-GESCHLOSSEN-20261127=17f2cb9eb2910c19;F-WORLDS=6f38872de153f62d' -split ';')) { $t = $p -split '=', 2; $D1[$t[0]] = $t[1] }

    function Get-Kurzhash([AllowNull()][string]$Text) {
        $n = if ($null -eq $Text) { '' } else { ($Text -replace '\s+', ' ').Trim() }
        ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($n)))).ToLowerInvariant().Substring(0, 16)
    }
    $Feld = @{ Name = $null }
    function Get-Text($e) {
        if ($e -is [string]) { return $e }
        if ($e -is [Collections.IDictionary]) {
            foreach ($f in 'statement', 'text', 'summary', 'description', 'value', 'title', 'content') {
                if ($e.Contains($f) -and $e[$f] -is [string]) { $Feld.Name = $f; return $e[$f] }
            }
        }
        return $null
    }

    $bytes = [IO.File]::ReadAllBytes($Datei)
    $sha = ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))).ToLowerInvariant()
    $m = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json -AsHashtable -Depth 200
    $meta = @('revision', 'schema', 'schema_version', 'updated_at', 'generated_at', 'last_actor', 'master_hashes', 'pending_transaction')
    $rev = if ($m.Contains('revision')) { $m['revision'] } else { 'fehlt' }
    '=== 1 - PC-Master'
    '  Revision {0} | SHA-256 {1}... | last_actor {2} | updated_at {3}' -f $rev, $sha.Substring(0, 16), $(if ($m.Contains('last_actor')) { $m['last_actor'] } else { '-' }), $(if ($m.Contains('updated_at')) { $m['updated_at'] } else { '-' })

    # Fundorte: jede ID mit Sammlung[Status]; Woerterbuecher und Listen bis zur zweiten Ebene
    $Orte = @{}
    $Zahl = [ordered]@{}
    $Facts = @{}
    $Work = [Collections.Generic.List[string]]::new()
    function Add-Ort([string]$Id, [string]$Ort) {
        if ([string]::IsNullOrWhiteSpace($Id)) { return }
        if (-not $Orte.ContainsKey($Id)) { $Orte[$Id] = [Collections.Generic.List[string]]::new() }
        if (-not $Orte[$Id].Contains($Ort)) { $Orte[$Id].Add($Ort) }
    }
    function Get-Eintraege($wert) {
        $liste = [Collections.Generic.List[object]]::new()
        if ($wert -is [Collections.IDictionary]) {
            foreach ($k in $wert.Keys) {
                $v = $wert[$k]; $id = [string]$k
                if ($v -is [Collections.IDictionary] -and $v.Contains('id') -and $v['id'] -is [string] -and $v['id']) { $id = $v['id'] }
                $liste.Add([pscustomobject]@{ Schluessel = [string]$k; Id = $id; Wert = $v })
            }
        } elseif ($wert -is [Collections.IEnumerable] -and $wert -isnot [string]) {
            foreach ($v in $wert) {
                if ($v -is [string]) { $liste.Add([pscustomobject]@{ Schluessel = $v; Id = $v; Wert = $v }) }
                elseif ($v -is [Collections.IDictionary] -and $v.Contains('id') -and $v['id'] -is [string]) { $liste.Add([pscustomobject]@{ Schluessel = $v['id']; Id = $v['id']; Wert = $v }) }
            }
        }
        return , $liste
    }
    foreach ($s in @($m.Keys | Sort-Object)) {
        if ($s -in $meta) { continue }
        $e = Get-Eintraege $m[$s]
        $Zahl[$s] = $e.Count
        foreach ($x in $e) {
            $st = if ($x.Wert -is [Collections.IDictionary] -and $x.Wert.Contains('status') -and $x.Wert['status']) { "[$($x.Wert['status'])]" } else { '' }
            Add-Ort $x.Id "$s$st"
            if ($x.Schluessel -ne $x.Id) { Add-Ort $x.Schluessel "$s$st" }
            # zweite Ebene, z. B. closed = { Gruppe: [IDs] } oder closed = { ID: { ... } }
            if ($x.Wert -is [Collections.IDictionary] -or ($x.Wert -is [Collections.IEnumerable] -and $x.Wert -isnot [string])) {
                foreach ($y in (Get-Eintraege $x.Wert)) { if ($y.Id -match '^[A-Z]+-|^[0-9a-f]{8}-') { Add-Ort $y.Id "$s.$($x.Schluessel)" } }
            }
            if ($s -eq 'facts') { $Facts[$x.Id] = $x.Wert }
            if ($s -eq 'work') {
                $w = $x.Wert; $own = '-'
                if ($w -is [Collections.IDictionary]) { foreach ($f in 'owner', 'actor', 'claimed_by') { if ($w.Contains($f) -and $w[$f]) { $own = [string]$w[$f]; break } } }
                $Work.Add(('    {0} {1} {2}' -f $x.Id, $(if ($st) { $st } else { '[-]' }), $own))
            }
        }
    }
    '  Sammlungen: ' + (@($Zahl.Keys | ForEach-Object { "$_=$($Zahl[$_])" }) -join ' | ')
    if ($Work.Count) { '  work (Id [Status] Eigentuemer):'; $Work }

    ''
    '=== 2 - 121 D1-Altzeilen (revision 58) im PC-Master'
    $Soll = @{ C = 'conflicts'; P = 'problems'; PLAN = 'plans'; R = 'requirements'; SRC = 'sources' }
    $Ergebnis = foreach ($id in $AltIds) {
        $pre = if ($id -match '^[0-9a-f]{8}-') { 'UUID' } else { ($id -split '-')[0] }
        $o = @(if ($Orte.ContainsKey($id)) { $Orte[$id] })
        $ziel = if ($Soll.ContainsKey($pre)) { $Soll[$pre] } else { '' }
        $b = if ($o.Count -eq 0) { 'FEHLT' }
             elseif ($ziel -and @($o | Where-Object { $_ -eq $ziel -or $_.StartsWith("$ziel[") }).Count) { 'PASSEND' }
             elseif (@($o | Where-Object { $_ -like 'closed*' }).Count) { 'IN_CLOSED' }
             else { 'ANDERE_SAMMLUNG' }
        [pscustomobject]@{ Id = $id; Praefix = $pre; Bewertung = $b; Fundort = ($o -join ', ') }
    }
    $Ergebnis | Group-Object Bewertung | Sort-Object Name | ForEach-Object { '  {0,-16} {1,4}' -f $_.Name, $_.Count }
    foreach ($z in @($Ergebnis | Where-Object Bewertung -ne 'PASSEND' | Sort-Object Bewertung, Id)) { '    {0,-16} {1,-40} {2}' -f $z.Bewertung, $z.Id, $z.Fundort }
    '  Hinweis: 4887b41d-8a29-4ec1-b19c-8fe0a4038735 ist in D1 leer (statement 0 Zeichen, subject leer).'

    ''
    '=== 3 - F-Fakten: PC-Master gegen D1 Rev 93 (Kurzhash, normierte Leerzeichen)'
    $gleich = 0; $abw = [Collections.Generic.List[string]]::new(); $ohneText = [Collections.Generic.List[string]]::new()
    foreach ($id in @($Facts.Keys | Sort-Object)) {
        if (-not $D1.ContainsKey($id)) { continue }
        $t = Get-Text $Facts[$id]
        if ($null -eq $t) { $ohneText.Add($id); continue }
        if ((Get-Kurzhash $t) -eq $D1[$id]) { $gleich++ } else { $abw.Add($id) }
    }
    $nurPc = @($Facts.Keys | Where-Object { -not $D1.ContainsKey($_) })
    $nurD1 = @($D1.Keys | Where-Object { -not $Facts.ContainsKey($_) })
    '  gemeinsam {0} (Text gleich {1}, abweichend {2}, ohne Textfeld {3}) | nur PC {4} | nur D1 {5} | Textfeld im PC: {6}' -f ($gleich + $abw.Count + $ohneText.Count), $gleich, $abw.Count, $ohneText.Count, $nurPc.Count, $nurD1.Count, $(if ($Feld.Name) { $Feld.Name } else { '-' })
    if ($abw.Count) { '  abweichend: ' + ($abw -join ', ') }
    if ($ohneText.Count) { '  ohne Textfeld: ' + ($ohneText -join ', ') }
    if ($nurD1.Count) { '  nur D1 (erste 20): ' + (@($nurD1 | Sort-Object | Select-Object -First 20) -join ', ') }
    if ($nurPc.Count) { '  nur PC (erste 20): ' + (@($nurPc | Sort-Object | Select-Object -First 20) -join ', ') }

    ''
    'Geaendert: nichts | status=R0_DONE | changes_applied=false | remote_changes_applied=false | secrets_printed=false'
}
