# Plan: Datensammlung für Routing-Vorklassifikator (Laya)

| Feld | Wert |
|---|---|
| Work-ID | `W-ROUTE-SAMPLES-20261221` |
| Status | **PLAN – NICHT AUSGEFÜHRT** (nichts geändert, keine Freigabe erteilt) |
| Ziel | Echte, geschwärzte Lana-Anfragen sammeln, um einen Vorklassifikator (z. B. Laya) an realen Daten zu trainieren und zu prüfen |
| Komponenten | Worker `lana-ai-router`, KV-Bindung `USAGE_KV`, Worker `lana-memory` (D1 `lana-memory`), carpuncle-server (Training) |
| Bereich | Lana KI / Betriebsgedächtnis. **Kein** Spielgedächtnis. |
| Erstellt | 21.12.2026, Cloud-Sitzung, nur auf Basis von Read-only-Messungen |

---

## 1. Ist-Zustand (gemessen am 21.12.2026, NUR LESEN)

### 1.1 Datenlage

| Quelle | Befund |
|---|---|
| D1 `lana-memory` (`011a148e-444d-4498-8009-bf567be81531`) | `facts` 242 (alle `project`), `decisions` 13, `events` 2 (`project`/`work`), `claims` 2, `meta` 1 (`revision`=93), `character_memory` 0. **Keine Anfrage-Protokolle.** |
| AI Gateway `lana-ai-gateway` | `collect_logs=true`, insgesamt **12 Logs** (20.–21.11.2026, 16–42 Eingabe-Token, Funktionstests). |
| Remote-Control-Rechner | keiner verbunden – Lana-API-Logs auf carpuncle-cloud/-server **nicht geprüft**. |
| Pilot Laya (Container, synthetische Daten) | DE 15/24 → 24/24 nach Feintuning, EN 19/24 → 24/24, ~90 ms/Anfrage CPU. **GETESTET (synthetisch), nicht PASS.** |

### 1.2 Live-Schema `lana-memory` (Readback, löst den historischen Schema-Widerspruch)

- `events(id, domain CHECK IN ('project','ops','game'), kind, actor, source, evidence_class, idempotency_key, character_id, payload_json, redacted, revision, created_at, UNIQUE(domain, idempotency_key))`
- `facts(… domain CHECK IN ('project','ops') …)`, `decisions`, `claims`, `meta`, `character_memory`
- Worker `lana-memory` bietet `POST /v1` mit `op` = `state.read`, `history.query`, `work.claim`, `work.release`, `event.append`, `test.record`, `decision.append`, `fact.append`. **Keine Lösch-/Aufbewahrungs-Operation.** Eingebautes `scrub` schwärzt nur PEM-Blöcke, `bearer …`, `api_key=…`, `secret=…`.

### 1.3 Worker `lana-ai-router` (Stand 20.12.2026 17:37 UTC)

- Endpunkte: `GET /health`, `POST /route` (Bearer-Token, geprüft über Service-Bindung `AUTH`, Audience `https://gateway.lana-ki.de/mcp`).
- Routing: **feste Reihenfolge mit Failover**, nur durch `prefer` beeinflussbar. Aktiv laut Budgets: `azure`, `groq`, `nvidia`, `xai`. Deaktiviert: `deepseek`, `openrouter`, `huggingface`, `fireworks`, `vertex`.
- Budgets/Idempotenz über Durable Object `USAGE_DO`.
- `USAGE_KV` ist gebunden, **im Code aber unbenutzt**.
- **Keinerlei Anfrage-Protokollierung.**
- Aufrufer laut Bindungen: `lana-ki-mcp-proxy` (`AI_ROUTER`). `lana-ki-chat` nutzt den Router nicht (eigene Anthropic-/Gemini-Anbindung).

### 1.4 Nebenbefunde (nicht Teil dieses Plans, eigene Work-ID nötig)

1. **Idempotenz-Einträge werden nie gelöscht:** `USAGE_DO` schreibt `idem:<key>` mit dem vollständigen Antwortinhalt (`content`) und prüft nur beim Lesen die TTL von 120 s. Die Inhalte bleiben unbegrenzt im DO-Speicher. Datenschutzrelevant → Bereinigung per DO-Alarm empfohlen.
2. `AZURE_API_VERSION = "2024-05-01-preview"` fest im Code – gegen aktuelle Azure-Doku prüfen.
3. H100-Bereitstellung `convaiinnovations--laya-multilingual` in Foundry-Projekt `carpu-2551`: Löschung freigegeben, aber **von hier nicht ausführbar** (kein Azure-Zugriff) – muss im Portal erfolgen.

---

## 2. Grundsätze

1. **Nur Betriebsgedächtnis.** Keine Anfragen aus dem KI Game, keine `character_id`, keine Spielerdaten.
2. **Opt-in je Aufrufer.** Protokolliert wird nur, wenn das Token-Subject (`sub`) auf einer Positivliste steht. Standard: aus.
3. **Schwärzen vor dem Speichern**, nicht erst beim Export.
4. **Protokollierung darf das Routing nie stören:** asynchron (`ctx.waitUntil`), Fehler werden verschluckt und nur gezählt.
5. **Automatische Löschung** nach fester Frist.
6. **Keine Secrets** in Payload, Logs oder Export; keine neuen Secrets nötig.
7. **Kein stiller Fallback:** Der spätere Klassifikator läuft zuerst im Schattenmodus.

---

## 3. Umsetzung in Phasen

### Phase 1 – Sammeln (Router-Patch) · Stufe **R3** (Cloudflare-Deploy)

**Speicherort (Empfehlung): `USAGE_KV` mit `expirationTtl`.**
Begründung: bereits gebunden, unbenutzt, automatische Löschung durch TTL, kein Schema-Eingriff in D1, keine neue Bindung.
Alternative: neue D1-Tabelle `route_samples` in `lana-memory` (braucht Migration, Lösch-Job und Änderung an zwei Workern).

**Änderungen am Worker `lana-ai-router` (minimaler Patch):**

| Punkt | Inhalt |
|---|---|
| Signatur | `fetch(request, env)` → `fetch(request, env, ctx)` |
| Neue Plain-Text-Variablen | `ROUTE_SAMPLE_SUBJECTS` (kommagetrennte Positivliste von `sub`), `ROUTE_SAMPLE_RATE` (0–1, Start `1`), `ROUTE_SAMPLE_TTL_DAYS` (Start `90`) |
| Bedingung | `sub` in Positivliste **und** Anfrage ohne Spielkennzeichen (`body.character_id`, `body.domain==="game"`, Header `x-lana-domain: game` → nie protokollieren) |
| Schlüssel | `rs:v1:<YYYY-MM-DD>:<sha256(sub + letzte Nutzernachricht)[0:32]>` – dedupliziert gleiche Anfragen |
| Wert (JSON) | `v`, `ts`, `sub_hash` (gehasht, nicht Klartext), `text` (letzte Nutzernachricht, geschwärzt, max. 2.000 Zeichen), `n_messages`, `has_system`, `max_tokens`, `prefer`, `provider`, `model`, `ok`, `attempts` (nur Provider + Fehlercode), `prompt_tokens`, `completion_tokens`, `latency_ms` |
| Nicht gespeichert | Systemprompt, frühere Nachrichten, Modellantwort, Token, IP, Header |
| Schwärzung | vorhandene `scrub`-Muster **plus** E-Mail-Adressen, Telefonnummern, IBAN, URLs mit Query-String, Zeichenfolgen ≥ 32 Zeichen aus Hex/Base64 (Schlüssel-artig), lokale Windows-Pfade unter `\env\` und `\.ssh\` |
| Fehlerverhalten | `ctx.waitUntil(put(...).catch(() => {}))`; Antwort an den Aufrufer unverändert |
| `/health` | zusätzlich `route_sampling: { enabled, subjects_count, ttl_days }` (keine Inhalte) |

**Ablauf:** Sicherung der aktuellen Version (Version-ID notieren) → Patch lokal → DryRun (`wrangler deploy --dry-run` bzw. Upload ohne Aktivierung) → Diff → **Einzelfreigabe** → Deploy → Readback (`/health`, Version-ID) → Test mit einer Testanfrage eines freigegebenen `sub` und einer eines nicht freigegebenen → KV-Readback (Schlüssel vorhanden/nicht vorhanden, Text geschwärzt) → Ergebnis in `events` (`ops`, `kind=work`).
**Rücksetzweg:** vorherige Worker-Version per Rollback aktivieren; `ROUTE_SAMPLE_RATE=0` als Not-Aus ohne Deploy.

### Phase 2 – Positivliste ermitteln · Stufe **R0**

Read-only feststellen, welche `sub`-Werte Thomas' eigene Clients tragen (z. B. MCP-Proxy, eigene Werkzeuge). Quelle: Metadaten in KV `ISSUED_TOKENS` / `CONTROL_AUDIT` (nur Schlüsselnamen und Subjects, keine Token-Werte). Ergebnis → Vorschlag für `ROUTE_SAMPLE_SUBJECTS`, Freigabe durch Thomas.

### Phase 3 – Labeln · Stufe **R2** (Live-Kosten)

1. Export der KV-Einträge (Prefix `rs:v1:`) in eine lokale JSONL-Datei auf carpuncle-server – **nicht** in Git, **nicht** in die Cloud-Sitzung.
2. **Lehrer-Labels** durch ein größeres Modell über den Router (`prefer: "azure"`, gpt-5-mini) mit festen Fragen (siehe Abschnitt 4). Kostenschätzung bei 500 Proben × ca. 600 Token: Größenordnung unter 1 USD laut den im Router hinterlegten Azure-Sätzen – vor Ausführung neu rechnen, **Freigabe erforderlich**.
3. **Stichprobenkontrolle durch Thomas:** 50 zufällige Proben (ca. 10 Minuten) in einer kleinen Prüfansicht. Übereinstimmung Lehrer ↔ Thomas wird gemessen; unter 85 % → Kategorien überarbeiten.

### Phase 4 – Training und Test · Stufe **R2** (carpuncle-server, CPU)

- Mindestmenge: **300 gelabelte Proben**, davon mindestens 20 je Klasse.
- Aufteilung **zeitlich** (ältere 80 % Training, neueste 20 % Test), damit keine Beinahe-Duplikate in beiden Teilen landen.
- Laya `laya.train.finetune` (`loss="soft-ce"`, `shuffle_options=("choice",)`), Kalibrierung auf eigenem Anteil.
- **Abnahmekriterien (PASS):** Genauigkeit ≥ 90 % auf dem Testteil für `domain`, ECE ≤ 0,10, bei Konfidenz < Schwelle Enthaltung statt Antwort; Latenz ≤ 150 ms auf carpuncle-server-CPU.
- Gegenprobe: Vergleich mit dem unveränderten Basismodell und mit einem Mehrheitsklassen-Baseline.

### Phase 5 – Schattenbetrieb · Stufe **R3**

Klassifikator als eigener Dienst auf carpuncle-server (kein Produktionsbetrieb vom PC/Laptop). Der Router fragt ihn an, **nutzt das Ergebnis aber noch nicht**, sondern schreibt Vorhersage + tatsächliches Ergebnis in die Probe. Nach mindestens zwei Wochen Auswertung → Entscheidung über aktive Nutzung (`prefer`-Vorschlag).

---

## 4. Vorgeschlagene Fragen für den Klassifikator

Ausgangspunkt ist Layas mitgeliefertes Router-Preset; Thomas entscheidet über Anpassung.

| Frage | Typ | Optionen | Zweck im Router |
|---|---|---|---|
| `difficulty` | score | trivial · einfach · mittel · schwer | kleines/günstiges vs. großes Modell |
| `domain` | choice | code · math_or_logic · writing · factual_lookup · data_analysis · chitchat | fachlich passender Provider |
| `needs_tools` | noul | ja/nein/unklar | MCP-/Werkzeugpfad |
| `is_sensitive` | noul | ja/nein/unklar | Ausschluss bestimmter Anbieter (z. B. Hosting-Region) |

---

## 5. Offene Entscheidungen für Thomas

1. Speicherort: **`USAGE_KV` mit TTL** (Empfehlung) oder D1-Tabelle `route_samples`?
2. Aufbewahrung: **90 Tage** angemessen?
3. Fragen und Kategorien aus Abschnitt 4 übernehmen oder anpassen?
4. Lehrer-Labeling über Azure gpt-5-mini (Kosten < 1 USD geschätzt) freigeben?
5. Reihenfolge: Phase 2 (R0) jetzt starten, Phase 1 (R3) erst nach Freigabe des konkreten Diffs?

## 6. Risiken und Grenzen

- **Datenmenge ist der Engpass:** Bisher gab es praktisch keinen echten Verkehr über den Router (12 Gateway-Logs in einem Monat). Ohne Nutzung sammeln sich keine Proben; die Sammlung lohnt erst, wenn Lana tatsächlich im Alltag über den Router genutzt wird.
- Schwärzung per Muster ist nicht vollständig; deshalb nur eigene Anfragen (Positivliste) und kurze Aufbewahrung.
- Sollen später fremde Nutzer protokolliert werden, sind Datenschutzhinweis und Einwilligung (DSGVO) vorher nötig.
- Lehrer-Labels übertragen Fehler des Lehrers; die Stichprobe durch Thomas begrenzt das.

## 7. Voraussetzungen, die aus der Cloud-Sitzung nicht erfüllbar sind

- Worker-Deploy und Export/Training auf carpuncle-server benötigen einen per Remote Control verbundenen Rechner bzw. lokale Wrangler-Anmeldung.
- Die Projektdateien unter `C:\Carpuncle Cloud\Lana KI` und der Master-State `config\lana-master-state.json` wurden nicht gelesen; Eintrag der Work-ID dort erfolgt über den Patch-Ablauf, sobald Zugriff besteht.
