# W-ROUTE-SAMPLES-20261221 – Phase 1: Diff und Testlauf

**Status: DryRun OK · Apply NICHT AUSGEFÜHRT (R3, Einzelfreigabe durch Thomas erforderlich)**

## Sicherung (Ist-Stand vor dem Patch, 21.12.2026)

| Worker | Deployment-ID | Version-ID | SHA-256 `worker.js` | Bytes |
|---|---|---|---|---|
| `lana-ai-router` | `fdd29a14-ed97-4856-832b-677683afdeb7` | `9bb2fc3a-86d7-4a50-b9df-c41e3adffb52` | `8c5ae5d00c6d127e7ab0a5c89b856e7e1015f577304474f5041c1b7ae2b0ae8a` | 19.744 |
| `lana-ki-mcp-proxy` | `412274d8-cc40-41bb-8d27-585ccbc18104` | `44bb2bb0-4fcd-4619-9ccc-a9bd6c4e814d` | `5f646cdee418e34d95ed3f768fcd3d38d3abed82a057f2eb7109e9b66f2a96ee` | 24.462 |

Rücksetzweg: Rollback auf die oben genannten Version-IDs (Cloudflare behält alle Versionen). Not-Aus ohne Deploy: `ROUTE_SAMPLE_RATE=0`.

## Änderungen

### `lana-ai-router` (Diff: `lana-ai-router.diff`, Ersetzungen: `lana-ai-router.edits.json`)
- Neue Hilfsfunktionen für Schwärzung, Positivliste, Probenschreiben (nach `PROVIDER_FUNCS`).
- `fetch(request, env)` → `fetch(request, env, ctx)`, Startzeit für Latenz.
- `/health`: zusätzliches Feld `route_sampling` (ohne Inhalte).
- Vor der Antwort: `ctx.waitUntil(writeRouteSample(...))` nur wenn `shouldSample(...)`.
- Erwarteter SHA-256 nach Patch: `f57cda2b1a707a79f3ca2a56c1c9f231b1c041bad95c597d829cd43c5dc1684c` (25.074 Bytes).

### `lana-ki-mcp-proxy` (2 Zeilen, Header-Ergänzung)
| Zeile | Werkzeug | Neu im Header an den Router |
|---|---|---|
| 174 | `lana_aria_dialogue` (Spiel) | `"x-lana-sample-domain": "game"` |
| 195 | `lana_ai_chat` (Betrieb) | `"x-lana-sample-domain": "ops"` |

Erwarteter SHA-256 nach Patch: `fea2111b0571b58ef93f08d450f4faa624a5282aff67e8e9eac52bf0e52d5491` (24.525 Bytes). Beide Anker kommen genau einmal vor; beide Router-Aufrufe des Proxys sind abgedeckt.

### Neue Plain-Text-Variablen am Router (beim Deploy zu setzen)
| Name | Wert |
|---|---|
| `ROUTE_SAMPLE_RATE` | `1` |
| `ROUTE_SAMPLE_TTL_DAYS` | `90` |
| `ROUTE_SAMPLE_SUBJECTS` | `access:<Thomas' Access-E-Mail>,wimse://identity.anthropic.com/org/org_01CJLTAeqkSztVpzmPfuVoxh/agent/*` – E-Mail wird beim Deploy eingesetzt, nicht in Git |

Alle bestehenden Bindungen (Secrets, `USAGE_DO`, `USAGE_KV`, `AUTH`) bleiben unverändert (`keep_bindings`).

## Testlauf (lokal, Node 22, gemockte Bindungen, ohne Netz und ohne Secrets)

`test_router.mjs` vergleicht alten und neuen Router: **17/17 PASS** (`test-ergebnis.txt`).
Abgedeckt: Opt-in-Logik (ops/game/ohne Header/fremdes Subject/fremde Org/Rate 0/Rate fehlt), Schwärzung (E-Mail, Telefon, IBAN, `api_key=`, Bearer/JWT, Hex-Hashes, Query-Strings, `…\env\…`, `~/.ssh/…`) ohne Überschwärzung normaler Wörter und Pfade, kein Systemprompt/keine Antwort/kein Klartext-Subject in der Probe, identische Antworten zum alten Router, KV-Ausfall ohne Auswirkung, Dedupe-Schlüssel, Aufruf ohne `ctx`, Reduktion von Provider-Fehlertexten auf Codes.

Nicht getestet: echte Cloudflare-Laufzeit (`ctx.waitUntil`, KV-TTL) – erfolgt nach Apply per Readback.

## Apply-Ablauf (nach Freigabe)

1. Proxy-Version hochladen (`keep_bindings`), Hash des hochgeladenen Skripts gegen erwarteten Wert prüfen, ausrollen.
2. Router-Version mit den drei neuen Variablen hochladen, Hash prüfen, ausrollen.
3. Readback: `/health` → `route_sampling.enabled=true, subjects_count=2, ttl_days=90`; aktive Version-IDs notieren.
4. Funktionstest: eine `lana_ai_chat`-Anfrage → genau ein KV-Schlüssel `rs:v1:*`, Text geschwärzt; eine `lana_aria_dialogue`-Anfrage → kein neuer Schlüssel.
5. Ergebnis als `ops`/`work`-Ereignis in `lana-memory` protokollieren.
