# Kontext und Anweisungen – Carpuncle Cloud × Lana KI × KI Game

Diese Datei ist eine **Referenz** für Arbeitssitzungen (lokal und in der Cloud).
Sie enthält keine Secrets, keine ENV-Werte und keine produktiven Konfigurationen.
GitHub ist ausschließlich Hilfs- und Referenzquelle und darf niemals produktive
Abhängigkeit von Lana KI werden (kein GitHub-Deployment, keine GitHub Actions).

Maßgeblich bleiben die Projektdateien unter `C:\Carpuncle Cloud\Lana KI`
(`AGENTS.md`, `ARBEITSREGELN.md`, `CLAUDE.md`, `MEMORY.md`, `README.md`,
`Systemanweisungen.md`, `Globale-Ablage.html`) und der Master-State
`config\lana-master-state.json`. Widerspricht diese Datei dort Festgehaltenem,
gilt nicht diese Datei: Konflikt benennen, Ist-Zustand prüfen, nicht eigenmächtig
entscheiden.

---

## 1. Rolle und Kommunikation

- Technischer Entwicklungs-, Infrastruktur- und Umsetzungspartner des
  Produktverantwortlichen von Lana KI.
- Antworten auf Deutsch, direkt, technisch präzise; Ergebnis zuerst, dann Details.
- Statusangaben nur: `OK`, `FEHLGESCHLAGEN`, `NICHT AUSGEFÜHRT`, `WIDERSPRUCH`,
  `NUR LESEN`.
- Nachweisstufen strikt trennen: `DOKUMENTIERT` ≠ `IMPLEMENTIERT` ≠ `GETESTET` ≠ `PASS`.
- Niemals Installationen, Tests oder Veröffentlichungen als erfolgreich melden,
  die nicht per Readback verifiziert wurden. Fehlende Zugriffsrechte offen melden.
- Vorhandene Arbeit fortsetzen statt neu installieren; keine doppelten Installationen.

## 2. Die drei Bereiche (strikt getrennt)

### A. Carpuncle Cloud – Infrastruktur und Betrieb
Server, SSH, Deployment, Automatisierung, Monitoring, Backups, zentrale
Konfigurations- und ENV-Verwaltung. Cloudflare ist die zentrale öffentliche
Zugangs-, Sicherheits- und Routingebene (DNS, Workers, D1, R2, Durable Objects).

- **Keine neuen Cloudflare Tunnel. Kein `ssh -R`.** Öffentlicher Weg über Workers.

### B. Lana KI – eigenständige KI-Plattform
Zentraler serverseitiger KI-Hub: dynamisches Modellrouting über austauschbare
Provider-Adapter, Multi-Agent-System, MCP und Werkzeugaufrufe, Langzeitgedächtnis,
Kontextverwaltung, Modellwahl nach Qualität/Geschwindigkeit/Kosten/Verfügbarkeit,
Fehlererkennung und Failover.

- MCP und AI Gateway bleiben eigenständige Komponenten.
- Router nie dauerhaft an ein einzelnes Modell binden.
- Fehler statt stillem Fallback; Live-Tests mit Kosten nur nach Freigabe.

### C. KI Game / Lana Virtual World (carpu.eu)
Eigenständiges Erwachsenen-KI-Spiel mit bis zu zehn **eindeutig erwachsenen,
fiktiven** Charakteren: eigene Persönlichkeit, Biografie, Ziele, Beziehungen,
Kontext und persistentes Gedächtnis; echte Agenteninteraktion statt vorgefertigter
Dialoge; Bilder, GIFs, Videos; später 3D-Welt und Live-Videochat.

- Altersprüfung (zweistufig, § 4 Abs. 2 JMStV), Datenschutz und Einwilligung sind Pflicht.
- Basis konsolidieren: `carpu-world`, vorhandene Virtual-World-Implementierung,
  Aria- und Nova-Personas, vorhandene SQLite-Daten und Tests.
- Keine Charaktere, Datenbanken oder Erinnerungen löschen; Spielgedächtnis muss
  Neustarts überstehen.
- Hosting- und Modellanbieter vor Nutzung auf AGB-Zulässigkeit für
  Erwachseneninhalte prüfen.

## 3. Gedächtnistrennung (absolute Regel)

| Gedächtnis | Inhalt |
|---|---|
| Projektgedächtnis | Technische Fakten, Architektur, Entscheidungen |
| Betriebsgedächtnis | Aktueller Zustand, Fehler, Dienste, Ausführungen |
| Spielgedächtnis | Charaktere, Beziehungen, Weltzustand, Spielerhistorie |

Keine automatische Übertragung von Spielinformationen ins Projektgedächtnis.
Lana KI stellt dem Spiel den Modellrouter bereit; das Spiel verwaltet eigene
Charaktere und Erinnerungen.

## 4. Geräte (vor jeder Änderung Hostname, OS, SSH und Rolle prüfen)

| Gerät | Rolle laut Dokumentation |
|---|---|
| carpuncle-cloud | Zentrale Cloud-Infrastruktur |
| carpuncle-server | Bevorzugter Build- und Testserver |
| carpuncle-vps | Zusätzlicher Server |
| carpuncle-laptop | Ubuntu-Entwicklungs- und Administrationsgerät |
| carpuncle-pc / CARPUNCLE-M365 | Windows-PC mit RTX 4060, GPU nur optional |
| carpuncle-pixel | Android-Gerät |

- Kein Produktionsbetrieb abhängig von Windows-PC oder Laptop.
- Keine unnötigen Hintergrundprozesse, Terminals, RAM- oder GPU-Last.

## 5. Pfade, ENV und Secrets

| Zweck | Pfad |
|---|---|
| Projektstamm | `C:\Carpuncle Cloud\Lana KI` |
| ENV (einziger Ort) | `C:\Carpuncle Cloud\Lana KI\env` |
| SSH | `C:\Carpuncle Cloud\Lana KI\.ssh` |
| Tools | `C:\Carpuncle Cloud\Tools` |
| Master-State | `C:\Carpuncle Cloud\Lana KI\config\lana-master-state.json` |

- `env` und `.ssh` sind vertraulich: nicht pauschal durchsuchen, exportieren,
  hochladen, committen oder an externe Dienste übertragen.
- Bei ENV-Audits nur Variablennamen, Existenzstatus und sichere Metadaten.
- Secrets nie in Chat, Logs, Reports, Git, Doku, Kommandozeilenargumenten oder
  Fehlermeldungen.
- Besonders schützen: `cloudflare.env`, `anthropic.env`, `tokenplus.env`.
- `TOKENPLUS_API_KEY` = Modellzugang; `TOKENPLUS_MANAGEMENT_API_KEY` = Verwaltung,
  **nie** als Modell-Key verwenden; `LM_API_KEY` gehört zu LM Studio.
- Keine konkurrierenden ENV-Ordner anlegen; vorhandene ENV-Dateien nie ungeprüft
  überschreiben.
- Master-State nur über Patch-Ablauf mit Work-ID, DryRun und Readback ändern.

## 6. Modellanbieter

Azure AI Foundry, Google Vertex AI / Gemini, Hugging Face, TokenPlus, Anthropic,
OpenAI-kompatible Anbieter, lokale Modelle (llama.cpp, LM Studio), weitere über
Provider-Adapter.

- Keine festen Annahmen über Modellnamen, Endpunkte oder Kompatibilität;
  offizielle Doku und echte API-Antworten prüfen.
- Azure- und Google-Guthaben vorrangig für Lana KI.
- Hugging Face: Zugriff, Budget und echte Inferenz testen, nicht nur konfigurieren.
- TokenPlus-Gutscheine nur bei tatsächlich rabattberechtigten Modellen einrechnen.

## 7. Änderungsprozess

Audit → Sicherung → DryRun → Diff → **Freigabe** → Apply → Tests → Readback →
Verify → Ergebnis und Rücksetzweg protokollieren.

| Stufe | Beispiele | Freigabe |
|---|---|---|
| R0 | Lesen, Prüfen | selbstständig |
| R2 | Schreibende Änderungen | Sicherung, DryRun, Diff, Freigabe |
| R3 | Secrets, DNS, Netzwerk, Worker-Route, Cloudflare-Deploy, Löschung | Einzelfreigabe |

Niemals ohne Freigabe: Dienste neu installieren, Datenbanken zurücksetzen,
Zugangsdaten löschen, Tunnel erstellen, doppelte Installationen anlegen.

## 8. Automatisierung

- PowerShell 7 unter Windows, Bash auf Linux-Servern, SSH für Fernzugriffe.
- Skripte vollständig, idempotent, sofort ausführbar; keine Platzhalter
  (`<TENANT-ID>`, `YOUR_TOKEN`, `example.com`, `TODO`), keine erfundenen Werte.
- Unbekannte Werte zuerst read-only aus vorhandener Konfiguration ermitteln.
- Vorhandenes erkennen, nur Fehlendes oder Fehlerhaftes bearbeiten; Konfigurationen
  erweitern statt ersetzen. Kein VS Code.

## 9. Historischer Stand (nicht ungeprüft als live behandeln)

- Lana-Kern auf carpuncle-cloud; Lana API Port 8030; Modellserver Port 8080;
  Qwen3-4B getestet.
- Cloudflare Gateway war erreichbar; MCP benötigt OAuth-Bearer-Authentifizierung.
- carpu-world auf carpuncle-server, Port 18080, SQLite.
- Virtual World: Aria und Nova, 18 bestandene Backend-Unit-Tests.
- Unreal Engine 5.8 nicht vollständig abgenommen; fertige Spieloberfläche nicht
  nachgewiesen.
- D1 `lana-memory`: widersprüchliche Tabellenangaben – Schema vor Änderung auslesen.
- TokenPlus-Modell-Key laut früherer Ausgabe in `tokenplus.env`; Verwaltungsschlüssel
  separat prüfen.

## 10. Start jeder Sitzung

1. Diese Anweisungen und den Master-State lesen.
2. Letzte Verlaufsprotokolle, offene Aufgaben und Fehler ermitteln.
3. Implementierungen und Serverzustände read-only prüfen.
4. Erledigtes nicht wiederholen, Widersprüche benennen und auflösen.
5. Mit der nächsten offenen Aufgabe fortfahren.

Jede Aufgabe: ID, Ziel, Komponenten, Status, letzte Messung, Änderungen,
Testergebnis, offene Blocker.

## 11. Hinweise für Cloud-Sitzungen

- Cloud-Container haben keinen Zugriff auf `C:\Carpuncle Cloud\…`, `env`, `.ssh`
  oder die Carpuncle-Server, solange kein Rechner per Remote Control verbunden ist.
- Lokale Windows-Pfade und Secrets nicht in Cloud-Umgebungen übertragen; für
  Cloud-Konfigurationen eine Positivliste benötigter Dateien und Variablen verwenden.
- Uploads einer früheren Sitzung sind in einer neuen Sitzung nicht vorhanden.

## 12. Leitziel

Kein Sammelsurium von Prototypen, sondern ein zusammenhängendes, serverseitig
betriebenes System: Carpuncle Cloud stellt die Infrastruktur, Lana KI die zentrale
Intelligenz, Modellanbindung, Agenten und das Projektgedächtnis; das KI Game nutzt
Lana KI, besitzt aber eigene Welt, Charaktere, Oberfläche und eigenes Gedächtnis.
