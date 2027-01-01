# DryRun LANA-20270101-001 – lana-ai-router ohne Azure

Stufe: **R3** (Cloudflare-Deploy). Stand: 01.01.2027. Status: **OK – ausgerollt 01.01.2027 22:22 UTC** (Einzelfreigabe „Router ausrollen“, Abschnitt 8).
Anlass: Entscheidung, die Azure-Ressource `carpu-2551-resource` gelöscht zu lassen
(endgültige Löschung laut Azure ab 23.12.2026, 21:23 UTC; ob sie erfolgt ist, NICHT GEPRÜFT).

## 1. Ist-Zustand (NUR LESEN, über die Cloudflare-API gelesen)

| Punkt | Wert |
|---|---|
| Worker | `lana-ai-router`, Konto „Carpuncle Cloud Lana-KI“ |
| Aktive Fassung | Version 19, `9bb2fc3a-86d7-4a50-b9df-c41e3adffb52`, 20.12.2026 17:37 UTC, 100 % |
| Vorige Fassung | Version 18, `44bec060-5bae-4464-9b4d-312e18b3711f` (27.11.2026, wrangler) |
| Code | `worker.js`, 379 Zeilen, SHA-256 `8c5ae5d00c6d127e7ab0a5c89b856e7e1015f577304474f5041c1b7ae2b0ae8a` |
| compatibility_date | 2026-11-17, keine Flags, usage_model standard |
| Bindings | 17 (AUTH, USAGE_DO, USAGE_KV, 2× plain_text, 12× secret_text); nur Namen geprüft |
| Erreichbar | workers.dev **aus**; einziger Aufrufer `lana-ki-mcp-proxy` über Binding `AI_ROUTER` |
| Reihenfolge heute | `azure → groq → nvidia → xai` (Anbieter mit Budget 0 sind bereits aus) |

Azure steht an erster Stelle. Welche Ressource in `AZURE_FOUNDRY_RESOURCE_ENDPOINT` steht, ist nicht
sichtbar (Secret), also NICHT GEPRÜFT.

## 2. Änderung (eine Stelle)

Das Muster im Code ist bereits vorhanden: Anbieter mit Budget 0 fallen aus der Reihenfolge heraus und
erscheinen in `/health` unter `providers_disabled`. Es wird nur das Azure-Budget auf 0 gesetzt.

```diff
 var PROVIDER_BUDGETS = {
-  azure: 5e5,
+  azure: 0,
+  // deaktiviert: Azure-Ressource carpu-2551-resource geloescht (Entscheidung Thomas, LANA-20270101-001)
   groq: 3e5,
   nvidia: 2e5,
```

- Fundstellen von `  azure: 5e5,`: genau 1 (Zeile 35).
- Neuer Code: 380 Zeilen, SHA-256 `868275b0addabea89d9ebcc46060ec092b48b31beedb1108d4c9af12f779dcb9`.
- Sonst bleibt alles gleich: keine Bindings, Secrets, Routen, Migrationen oder Einstellungen werden geändert.

## 3. Auswirkung

- Neue Reihenfolge: `groq → nvidia → xai`. Kein vergeblicher Azure-Versuch mehr pro Anfrage.
- `prefer: "azure"` wird ignoriert; der Router meldet dann den vorhandenen Hinweis „deaktiviert (Budget 0)“.
- Kosten: Azure fällt weg (Tagesbudget bisher 5 USD). Fällt groq und nvidia aus, landet die Anfrage
  bei xai (teuerster verbleibender Anbieter, Tagesbudget 2 USD) – das galt auch vorher schon als dritte Stufe.
- Die drei Azure-Secrets bleiben im Worker, werden aber nicht mehr benutzt. Entfernen ist eine eigene
  R3-Aufgabe.

## 4. Sicherung

Cloudflare hält Version 19 (`9bb2fc3a-…`) weiter vor; sie ist die Sicherung. SHA-256 des Codes siehe oben.
Vor dem Apply wird geprüft, dass Version 19 noch die aktive Fassung ist. Ist sie es nicht, bricht der
Apply ab.

## 5. Apply (erst nach Einzelfreigabe)

1. Aktive Fassung lesen; muss `9bb2fc3a-…` mit 100 % sein, Code-SHA muss `8c5ae5d0…` sein.
2. Neue Fassung hochladen (Worker-Versions-API), `main_module: worker.js`, `compatibility_date: 2026-11-17`,
   alle vorhandenen Bindings beibehalten (`keep_bindings`), keine Secret-Werte im Request.
3. Neue Fassung mit 100 % ausrollen, Vermerk `LANA-20270101-001`.

## 6. Tests und Readback (kostenlos)

- Aktive Fassung ist die neue Version mit 100 %.
- Ausgerollter Code hat SHA-256 `868275b0…`; Diff zu Version 19 ist genau die Stelle aus Abschnitt 2.
- Bindings: dieselben 17 Namen und Typen wie vorher.
- `/health` ist von außen nicht erreichbar (workers.dev aus). Ein Funktionstest über `lana_ai_chat`
  ruft ein Modell auf und kostet daher Geld. Er braucht eine eigene Freigabe und wird nicht automatisch ausgeführt.

## 7. Rücksetzweg

Version 19 (`9bb2fc3a-86d7-4a50-b9df-c41e3adffb52`) wieder mit 100 % ausrollen. Das geht ohne neuen Upload,
und die Secrets bleiben unverändert.

## 8. Ergebnis Apply (01.01.2027)

| Schritt | Ergebnis |
|---|---|
| Vorbedingung | OK – aktiv Version 19 `9bb2fc3a-…` mit 100 %, zugleich neueste Version; Code-SHA `8c5ae5d0…` |
| Upload | OK – Version 20 `f38d3a23-7053-4e6e-8be8-749f8eda6d1c`; alle 17 Bindings per `inherit` (strict) übernommen, keine Secret-Werte gesendet |
| Bindings-Readback | OK – 17 Namen und Typen identisch mit Version 19 |
| Deployment | OK – `5874c5b9-e06a-425f-97e6-50fd1a1869c7`, 22:22:41 UTC, Version 20 mit 100 % |
| Code-Readback | OK – 380 Zeilen, SHA-256 `868275b0…`, `azure: 0` in `PROVIDER_BUDGETS` |
| Funktionstest | NICHT AUSGEFÜHRT – `/health` von außen nicht erreichbar; Modellaufruf kostet Geld und braucht eigene Freigabe |

Wirksame Reihenfolge laut Code: `groq → nvidia → xai`. Nachweisstufe: IMPLEMENTIERT und auf Codeebene verifiziert, nicht im Betrieb GETESTET.

Rücksetzweg: Version 19 `9bb2fc3a-86d7-4a50-b9df-c41e3adffb52` mit 100 % ausrollen.
