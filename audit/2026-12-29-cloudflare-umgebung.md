# R0-Messung 29.12.2026 – Cloudflare-Umgebung

Nur gelesen. Keine Änderung an DNS, Workern, Access, Tunneln, D1 oder Servern.
Zeitraum: 29.12.2026, 21:29–21:33 Europe/Berlin.
Quelle: Cloudflare-API des Kontos „Carpuncle Cloud Lana-KI“ und öffentliche GET-Aufrufe.
Keine Secret-Werte. Server-IP-Adressen sind hier nicht wiederholt.

Cloud-Sitzung ohne Zugriff auf `C:\Carpuncle Cloud\Lana KI`, `env`, `.ssh` und die Carpuncle-Server.
Kein Self-Hosted-Worker verbunden. Lana-MCP in dieser Sitzung nicht angemeldet.

## Live bestätigt

- Sechs Zonen aktiv, Plan Free: `carpu.eu`, `carpuncle.de`, `carpuncle.eu`, `carpu.org`, `lana-ki.app`, `lana-ki.de`.
- Worker `ai-gateway-proxy` bedient `gateway.lana-ki.de` und `gateway.lana-ki.app`.
- `GET https://gateway.lana-ki.de/` → 200, `mcp_endpoint` `/mcp`, Webhook-Pfad `/webhooks/cloudflare`.
- `GET https://gateway.lana-ki.de/mcp` und `https://gateway.lana-ki.app/mcp` → 401 `missing_token`, Bearer.
- OAuth-Metadaten: Aussteller `https://auth.lana-ki.de`, Authorize und Token dort, Ressourcen beide Gateway-MCP-URLs.
- `https://auth.lana-ki.de/oauth2/authorize` → 302 auf `https://lana-ki.cloudflareaccess.com/cdn-cgi/access/login/auth.lana-ki.de`.
- `https://docs.lana-ki.de` → 302 auf `https://lana-ki.cloudflareaccess.com/cdn-cgi/access/login/docs.lana-ki.de`.
- `https://memory.lana-ki.de/health` → 200, `service=lana-memory`, `revision=93`.
- `GET https://gateway.lana-ki.de/webhooks/cloudflare` → 405, `Allow: POST`.
- `https://hub.lana-ki.app/` → 200, Titel `Lana Hub`, ohne Access-Umleitung.
- `https://hub.lana-ki.app/health` → 401, Bearer `lana-hub`.
- AI Gateway `lana-ai-gateway`: `authentication=true` (am 08.12.2026 noch `false`).
- D1 `lana-memory`: Metadaten weiter `num_tables=0`. Schema: 13 Tabellen, darunter `character_memory` und `hub_*`.
- Tunnel Bestand, beide `healthy`: `lana-cloud`, `lana-pixel-ssh`.
- Access-App „Lana“ auf `https://gateway.lana-ki.de/mcp` ist Typ `bookmark`.

## Nicht vorhanden oder fehlgeschlagen

- In Zone `lana-ki.app` kein DNS-Eintrag `webhook.lana-ki.app` und kein Wildcard.
- `https://webhook.lana-ki.app/` aus dieser Sitzung: TLS-Handshake ohne Zertifikat.
- In Zone `carpu.org` kein Eintrag `*.carpu.org` und kein `www.carpu.org`. Route nur `carpu.org/*` → `lana-ki-landing`.
- `https://app.carpu.eu` lieferte um 21:30 Europe/Berlin HTTP 502 und um 21:58 Europe/Berlin HTTP 530, `error code: 1033`. Der CNAME zeigt auf den Tunnel `lana-cloud`.
- Worker ohne eigene Custom Domain in der Domain-Liste: unter anderem `lana-ki`, `lana-ki-mcp-proxy`, `lana-discord`, `lana-ai-router`, `lana-gedaechtnis`.

## Widersprüche zu dieser Anfrage

- Gewünscht: Gateway-Server `carpuncle-laptop`. Gemessen: öffentliches Gateway ist der Worker, nicht der Laptop. Landing `carpu.org` trug beim PowerShell-Lauf den Titel `carpuncle-laptop · Carpuncle Cloud`. Das belegt die Landing-Seite, nicht den MCP-Ursprung.
- Gewünscht: alle Webhooks auf `https://webhook.lana-ki.app/`. Gemessen: dieser Name fehlt in der Zone. Vorhanden ist der POST-Pfad am Gateway.
- Gewünscht: Login nur über Cloudflare-Access-Konto. Gemessen: Hub und MCP nutzen eigene Bearer. Access schützt Docs und den OAuth-Authorize-Pfad.
- Regel: kein Produktionsbetrieb abhängig vom Laptop. Ein Gateway auf dem Laptop würde diese Regel verletzen.

## Nicht ausgeführt

Keine DNS-Anlage, kein Worker-Deploy, keine Access-App, keine Tunneländerung, kein Rettungsskript, keine Passwortänderung.
