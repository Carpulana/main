# R0-Befund 21.12.2026 – Azure und carpu-world auf drei Servern

Quelle: PowerShell-Ausgaben vom Carpuncle-PC, 21.12.2026, Server-Abfrage 21:24 UTC.
Alle Abfragen nur lesend. Keine IDs, IP-Adressen oder Secrets in dieser Datei.
Bereich: Betriebsgedächtnis (Messung), keine Spielinhalte.

## 1. Azure

| Prüfung | Ergebnis | Status |
|---|---|---|
| Ziel-Abonnement „Azure subscription 1“ (bisheriger Lana-Tenant) | `Disabled` | FEHLGESCHLAGEN |
| GPU-Kontingente swedencentral (`az vm list-usage`) | Exit 0, aber leere Ausgabe | NICHT AUSSAGEKRÄFTIG |
| NVIDIA T4 `Standard_NC4as_T4_v3` in swedencentral | angeboten, Zonen 2 und 3, keine Einschränkung | NUR LESEN |
| Foundry-Endpunkt `carpu-2551-resource` | HTTP 404 „Subdomain does not map to a resource“ | FEHLGESCHLAGEN |
| Agenten `lana-agent`, `stoic-agent-1kd708p14w` | nicht lesbar (404 am Endpunkt) | FEHLGESCHLAGEN |
| Provider `Microsoft.CognitiveServices` im Ziel-Abo | `Registered` | NUR LESEN |

Aktive Abonnements gibt es nur im zweiten Tenant: „Subscription 1“, „carpu.lana“,
„Azure subscription“. Welches davon Guthaben trägt, ist nicht gemessen.

Folgerung: Der bisherige Azure-Weg (Abo + Foundry-Ressource `carpu-2551`) ist tot.
Keine GPU-Bereitstellung und kein Agententest möglich, bevor feststeht, welches aktive
Abo und welche Foundry-Ressource für Lana gelten.

## 2. carpu-world

| Merkmal | carpuncle-cloud | carpuncle-server | carpuncle-vps |
|---|---|---|---|
| Dienst `carpu-world.service` | active, enabled, seit 20.12. 16:47 UTC | active, enabled, seit 20.12. 09:36 UTC | nicht vorhanden |
| Verzeichnis | `/opt/carpu-world/cloud-production` | `/opt/carpu-world` | – |
| Port laut Startzeile | 18084 (nicht im Portfilter geprüft) | 18080 (lauscht, `/health` 200) | – |
| Modellweg des Spiels | nicht in Startzeile | `--default-llm-url 127.0.0.1:18081/v1` | – |
| Port 18081 | lauscht nicht | **lauscht nicht** | lauscht nicht |
| Port 18090 | lauscht, `/health` 200 (Dienst unbekannt) | – | – |
| LLM `:8080/v1/models` | 200 | 200 | 200 |
| LLM `:8081/v1/models` | 200 | – | – |
| Code-Hash `carpu_server.py` | `f246afa114b39ba6` | `f659b2dbb683a4eb` | – |
| SQLite | `cloud-production/carpu_world.sqlite3`, 90 112 Byte, geändert 20.12. 12:25 | `data/carpu_world.sqlite3`, 90 112 Byte, geändert 20.12. 09:36 | – |
| Tabelle `message_hearers` | vorhanden (0 Zeilen) | fehlt | – |
| Wochen-Konsolidierung | – | Timer aktiv | – |
| SSH-Weiterleitungen (`-R`/`-L`) | keine | keine | keine |
| Proxy-Konfiguration für 18080/18090 | keine gefunden | keine gefunden | keine gefunden |

Datenbestand beider Datenbanken gleich: 1 Figur, 6 Szenarien, 6 Entwicklungseinträge,
6 Wissenseinträge, 12 Nachrichten, 12 Einstellungen, 0 Medienaufträge.

## 3. Bewertung

- Zwei laufende carpu-world-Installationen mit unterschiedlichem Code und Schema:
  verstößt gegen „keine doppelte Spielinstallation“.
- Die Server-Installation zeigt auf ein Modell an Port 18081, dort lauscht nichts:
  Figuren können dort nicht antworten, solange kein Fallback greift (nicht geprüft).
- Öffentlich ist laut Cloudflare nur `app.carpu.eu` → Tunnel `lana-cloud` →
  `127.0.0.1:18101` auf carpuncle-cloud. Weder 18080, 18084 noch 18090 ist dieser Port.
  Was auf 18101 läuft, ist nicht gemessen.
- Dokumentiert waren Aria und Nova; gemessen ist 1 Figur.
- Die Figuren-Tabelle heißt `girls`. Für ein Erwachsenen-Spiel ist der Name
  missverständlich; Umbenennung (z. B. `characters`) nur per Migration mit Sicherung
  und Freigabe.

## 4. Nächste R0-Messungen (ohne Änderung)

1. carpuncle-cloud: Was lauscht auf 18084, 18090 und 18101 (`ss -ltnp`, Unit-Namen).
2. carpuncle-server: Antwortet die Spiel-API ohne Modell, oder schlägt jede Figur fehl?
3. Azure: Guthaben und Foundry-Ressourcen der drei aktiven Abos (nur Namen, Region, Status).
4. Spiel-Tabelle `girls`: Spaltennamen und Altersfeld (ohne Inhalte auszugeben).
