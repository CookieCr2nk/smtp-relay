# smtp-relay

Mail-Gateway (MX) vor einem beliebigen Mailserver. Postfix nimmt Mails an, rspamd filtert Spam, die Mails gehen an den Zielserver weiter. Läuft direkt auf Debian 13, ohne Docker. Optional kann der Mailserver ausgehend über das Gateway senden (SMTP-Login auf Port 587).

DKIM und die übrige Mailserver-Funktion bleiben beim Zielserver.

## Struktur

- `config/setup.env.example`: alle Variablen. Kopie nach `config/setup.env` anlegen (wird nicht eingecheckt).
- `templates/postfix/main.cf.tmpl`, `templates/rspamd/local.d/actions.conf.tmpl`: Vorlagen mit `${VARIABLE}`.
- `scripts/render.sh`: erzeugt `build/` aus Vorlagen und Setup-Datei, prüft Pflichtvariablen.
- `scripts/install.sh`: rendert, installiert Postfix und rspamd, kopiert die Konfiguration, legt SASL-Benutzer an, lädt Dienste neu. Als root ausführen.
- `scripts/update.sh`: `git pull --ff-only` und danach `install.sh`.
- `scripts/test-mail.sh`: sendet eine Testmail über das Gateway (benötigt `swaks`).

## Ablauf auf dem Server

```
git clone <repo> /opt/smtp-relay
cd /opt/smtp-relay
cp config/setup.env.example config/setup.env   # Werte anpassen
sudo scripts/install.sh
sudo scripts/test-mail.sh absender@example.org empfaenger@example.com
```

Aktualisieren: `sudo scripts/update.sh`.

## Offene Punkte

- Ausgehend gilt nur auf Port 587 (Submission) mit TLS und Login. `OUTBOUND_RELAY_DOMAINS` legt fest, welche Absenderdomains dort erlaubt sind. Port 25 nimmt keinen Login an.
- Die SASL-Realm-Zuordnung (`saslpasswd2 -u`) muss auf dem Server mit einem Test-Login geprüft werden.
- rspamd kommt aus dem offiziellen Repo (`rspamd.com/apt-stable`), das `install.sh` einrichtet. Die Angaben dazu stammen aus der rspamd-Dokumentation, konnten aus dieser Umgebung aber nicht selbst geprüft werden. Bei einem Fehler beim Repo-Setup zuerst die Quelle prüfen.
- Postfix und rspamd sind lokal nicht installiert. `postfix check` und `rspamadm configtest` sind deshalb nicht gelaufen.
- Milter-Socket ist der Standard von rspamd (127.0.0.1:11332). Nicht geändert.
