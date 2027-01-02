# LANA-20270102-001 – D1-Abgleich lana-memory ohne Spielbezug

Status: **DOKUMENTIERT – nichts an D1 oder Master geändert (NICHT AUSGEFÜHRT)**

## Entscheidung (Produktverantwortlicher, 02.01.2027)

„Spielbezug ausschließen“: Einträge mit Spielbezug werden beim Abgleich PC-Master → D1 `lana-memory`
(Projektgedächtnis) **nicht** übertragen. Grundlage: Gedächtnistrennung (Projekt ≠ Spiel).

Noch nicht im Master-State eingetragen (das geht nur über den Patch-Ablauf mit Work-ID, DryRun und Readback).

## Ausgeschlossen (9 IDs, nur am PC, laut Test-LanaD1AbgleichDryRun vom 01.01.2027 23:47)

| ID | Sammlung |
|---|---|
| C-VIRTUALWORLD-VORARBEIT-UEBERSEHEN-20261127 | conflicts |
| F-KI-GAME-CLOUD-20261220 | facts |
| F-KI-GAME-STAND-20261202 | facts |
| F-KI-GAME-THINK-20261220 | facts |
| F-KI-GAME-WOCHENLAUF-20261221 | facts |
| P-KI-GAME-ANTWORTZEIT-20261220 | problems |
| P-KI-GAME-SICHERUNG-20261220 | problems |
| PLAN-VIRTUAL-WORLD-MEILENSTEIN | plans |
| PLAN-VIRTUALWORLD-VORARBEIT-INTEGRIEREN | plans |

Erkennungsmuster (Test-LanaD1AbgleichDryRun): `(^|-)(KI-GAME|ARIA|NOVA|VIRTUALWORLD|VIRTUAL-WORLD|CARPU-WORLD|GAME|SPIEL|PERSONA|CHARACTER)(-|$)` auf der ID.

## Bereits in D1.facts (Domain `project`), nicht Teil dieser Entscheidung

`F-ARIA-APARTMENT-3D-PREVIEW-20261130`, `F-ARIA-PERSONA-WORLDEVENTS-20261127`,
`F-VIRTUALWORLD-GAME-MEMORY-TOOLS-20261127`, `R-DOKUMENTE-GAME-CLOUD`. Entfernen wäre eine Löschung (R3) und braucht
eine eigene Entscheidung. Dazu gehört auch die leere Tabelle `character_memory` in der Projekt-Datenbank.

## Verbleibender Abgleich (Vorschlag, je Schritt R3 mit Einzelfreigabe)

| Vorgang | Anzahl | Offen |
|---|---:|---|
| INSERT, ohne Spielbezug | 87 | 55 davon `facts`; die übrigen 32 (conflicts, problems, plans, requirements, sources) übernimmt der Importer laut statischer Prüfung nicht |
| INSERT decisions | 1 | `D-AZURE-LANA-AGENT-GELOESCHT` |
| Abschluss abbilden | 5 | D1.facts hat keine Status-Spalte: Abbildungsform entscheiden |
| UPDATE Text | 5 | dieselben 5 geschlossenen P-Einträge; am PC nur `at`/`proof`/`evidence` |
| DELETE leere Zeilen | 2 | UUID-Zeilen in facts und decisions (Länge 0) |

Vorgesehener Schreibweg: der vorhandene Single-Writer `scripts\Import-LanaMemoryToD1.ps1` (kein zweiter Weg).
Ob er Einträge ausschließen kann, ist NICHT GEPRÜFT → `scripts/Block-LanaImporterAuswahl-20270102.ps1` (R0).
