# Plan: Datensammlung für Routing-Vorklassifikator (Laya)

| Feld | Wert |
|---|---|
| Work-ID | `W-ROUTE-SAMPLES-20261221` |
| Status | Phase 2 **OK (NUR LESEN, 21.12.2026)** · Phase 1 **DryRun OK, 17/17 Tests PASS, Apply NICHT AUSGEFÜHRT** (siehe `docs/patches/W-ROUTE-SAMPLES-20261221/`) · Phasen 3–5 offen · Vorbedingung vor Apply: separater Zugangsbefund (nicht im Repo) |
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
- `workers.dev` des Routers ist deaktiviert (`enabled=false`); erreichbar über die Service-Bindung. Eigene Zonen-Routen nicht geprüft.
- **Zwei Aufrufstellen im MCP-Proxy, beide mit dem weitergereichten Token des Aufrufers und ohne Kennzeichnung des Bereichs:**
  - `lana_ai_chat` – allgemeiner Chat (Betrieb/Projekt).
  - `lana_aria_dialogue` – **Spieldialog** mit einer Figur (Systemprompt „Du bist … in der Lana-Virtual-World-Apartmentwelt“, schreibt danach in `character_memory`).
  → Der Router kann Spiel- und Betriebsanfragen heute **nicht unterscheiden**.

### 1.4 Nebenbefunde (nicht Teil dieses Plans, eigene Work-ID nötig)

0. Ein weiterer Befund zur Zugangskontrolle wird **nicht im Repo** geführt (öffentliches Repository); Behandlung separat mit Thomas.
1. **Idempotenz-Einträge werden nie gelöscht:** `USAGE_DO` schreibt `idem:<key>` mit dem vollständigen Antwortinhalt (`content`) und prüft nur beim Lesen die TTL von 120 s. Die Inhalte bleiben unbegrenzt im DO-Speicher. Datenschutzrelevant → Bereinigung per DO-Alarm empfohlen.
2. `AZURE_API_VERSION = "2024-05-01-preview"` fest im Code – gegen aktuelle Azure-Doku prüfen.
3. **Kiro registriert sich bei jedem Start neu:** `ISSUED_TOKENS` enthält 624 Einträge `client:*` (Stichprobe 25: 24 × `kiro` mit wechselndem `localhost`-Port, 1 × `Claude` / `claude.ai`), TTL 30 Tage. Harmlos, aber unnötiges Wachstum.
4. `CONTROL_AUDIT` ist an `lana-ki-auth` gebunden, wird dort aber nicht benutzt (11 Schlüssel: `configuration` 2, `evidence` 6, `governance` 2, `tasks` 1 – von anderer Stelle geschrieben).
5. H100-Bereitstellung `convaiinnovations--laya-multilingual` in Foundry-Projekt `carpu-2551`: Löschung freigegeben, aber **von hier nicht ausführbar** (kein Azure-Zugriff) – muss im Portal erfolgen.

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
| Neue Plain-Text-Variablen | `ROUTE_SAMPLE_SUBJECTS` (kommagetrennt; Eintrag mit `*` am Ende = Präfix), `ROUTE_SAMPLE_RATE` (0–1, Start `1`), `ROUTE_SAMPLE_TTL_DAYS` (`90`, freigegeben) |
| Bedingung | **Standard: nie protokollieren.** Nur wenn Header `x-lana-sample-domain: ops` gesetzt ist **und** `sub` auf der Positivliste steht. Jeder andere Wert (insbesondere `game`) oder fehlender Header → keine Probe. |
| Schlüssel | `rs:v1:<YYYY-MM-DD>:<sha256(sub + letzte Nutzernachricht)[0:32]>` – dedupliziert gleiche Anfragen |
| Wert (JSON) | `v`, `ts`, `sub_hash` (gehasht, nicht Klartext), `text` (letzte Nutzernachricht, geschwärzt, max. 2.000 Zeichen), `n_messages`, `has_system`, `max_tokens`, `prefer`, `provider`, `model`, `ok`, `attempts` (nur Provider + Fehlercode), `prompt_tokens`, `completion_tokens`, `latency_ms` |
| Nicht gespeichert | Systemprompt, frühere Nachrichten, Modellantwort, Token, IP, Header |
| Schwärzung | vorhandene `scrub`-Muster **plus** E-Mail-Adressen, Telefonnummern, IBAN, URLs mit Query-String, Zeichenfolgen ≥ 32 Zeichen aus Hex/Base64 (Schlüssel-artig), lokale Windows-Pfade unter `\env\` und `\.ssh\` |
| Fehlerverhalten | `ctx.waitUntil(put(...).catch(() => {}))`; Antwort an den Aufrufer unverändert |
| `/health` | zusätzlich `route_sampling: { enabled, subjects_count, ttl_days }` (keine Inhalte) |

**Zusätzliche Änderung am Worker `lana-ki-mcp-proxy` (wegen Befund 1.3):**

| Aufrufstelle | Neuer Header an den Router |
|---|---|
| `lana_ai_chat` | `x-lana-sample-domain: ops` |
| `lana_aria_dialogue` | `x-lana-sample-domain: game` (Router protokolliert nie) |

Damit ist die Gedächtnistrennung technisch erzwungen: Spieldialoge können nicht ins Betriebsgedächtnis gelangen, auch nicht bei gleichem Token. Beide Worker werden gemeinsam ausgerollt, zuerst der Proxy, dann der Router.

**Ablauf:** Sicherung der aktuellen Version (Version-ID notieren) → Patch lokal → DryRun (`wrangler deploy --dry-run` bzw. Upload ohne Aktivierung) → Diff → **Einzelfreigabe** → Deploy → Readback (`/health`, Version-ID) → Test mit einer Testanfrage eines freigegebenen `sub` und einer eines nicht freigegebenen → KV-Readback (Schlüssel vorhanden/nicht vorhanden, Text geschwärzt) → Ergebnis in `events` (`ops`, `kind=work`).
**Rücksetzweg:** vorherige Worker-Version per Rollback aktivieren; `ROUTE_SAMPLE_RATE=0` als Not-Aus ohne Deploy.

### Phase 2 – Positivliste ermitteln · Stufe **R0** · **OK (21.12.2026)**

Ergebnis aus Code von `lana-ki-auth` und KV-Metadaten (keine Token-Werte gelesen):

- Tokens sind **zustandslos** (HMAC-JWT, 900 s) und werden nicht gespeichert. Tatsächlich genutzte Subjects sind daher nur über künftige Proben (`sub_hash`) messbar.
- Mögliche `sub`-Formen:
  - `access:<E-Mail>` – Mensch über Cloudflare Access + OAuth (Clients `kiro`, `Claude`/claude.ai).
  - `wimse://identity.anthropic.com/org/org_01CJLTAeqkSztVpzmPfuVoxh/agent/<id>` – Anthropic-Agenten der eigenen Organisation (JWT-Bearer).
  - `client:<id>` – praktisch unerreichbar, da `/oauth2/authorize` eine E-Mail aus Access verlangt.

**Vorschlag `ROUTE_SAMPLE_SUBJECTS`:**
1. `access:` + Thomas' Access-E-Mail (Wert wird beim Deploy gesetzt, nicht in Git).
2. Optional `wimse://identity.anthropic.com/org/org_01CJLTAeqkSztVpzmPfuVoxh/agent/*` (eigene Agenten; enthält auch Test- und Automatisierungsaufrufe).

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

## 5. Entscheidungen

**Freigegeben durch Thomas am 21.12.2026 („Empfehlungen freigeben“):**
- Speicherort `USAGE_KV` mit TTL.
- Aufbewahrung 90 Tage.
- Fragen und Kategorien aus Abschnitt 4 (Laya-Router-Preset).
- Phase 2 jetzt (R0); Phase 1 erst nach Freigabe des konkreten Diffs.
- Positivliste: `access:`-Eintrag **plus** Anthropic-Agenten-Präfix (Entscheidung 21.12.2026).

**Noch offen:**
- Lehrer-Labeling über Azure gpt-5-mini (Kosten < 1 USD geschätzt).
- Separater Zugangsbefund (nicht im Repo).
- Apply des Phase-1-Diffs für `lana-ki-mcp-proxy` **und** `lana-ai-router` (R3, Einzelfreigabe).

### Ursprüngliche Fragen (Stand 21.12.2026, vor Freigabe)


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
