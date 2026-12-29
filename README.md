# smtp-relay

Mail-Gateway (MX) vor einem beliebigen Mailserver: Postfix nimmt Mails an, rspamd filtert Spam, Weiterleitung an den Zielserver. Läuft direkt auf Debian 13, ohne Docker. Optional kann der Mailserver ausgehend über das Gateway senden (SMTP-Login).

## Struktur

- `config/setup.env.example`: alle Variablen. Kopie nach `config/setup.env` anlegen.
- `templates/`: Postfix- und rspamd-Vorlagen mit Platzhaltern.
- `scripts/`: Installation, Rendern der Konfiguration, Update (folgt in späteren Schritten).

## Status

Schritt 1 (Variablen und Struktur) erledigt. Postfix, rspamd und Skripte folgen.
