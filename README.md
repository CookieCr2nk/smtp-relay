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

## Neuer Server in einem Schritt

Voraussetzungen: frischer Debian-13-Server, Root-Zugriff, DNS-Name für das Gateway, Port 80 frei für die Zertifikatsausstellung. Mit `LE_ENABLE=yes` holt `install.sh` das Zertifikat über `scripts/cert.sh` selbst. Mit `LE_ENABLE=no` müssen die Dateien unter `TLS_CERT_FILE`/`TLS_KEY_FILE` schon liegen.

Zertifikate: certbot erneuert über seinen Timer. Der Deploy-Hook unter `/etc/letsencrypt/renewal-hooks/deploy/smtp-relay.sh` lädt Postfix und rspamd nach jeder Erneuerung neu. Ausgestellt wird im kurzlebigen Profil (`--required-profile shortlived`). `install.sh` bricht ab, wenn certbot älter als 4.0.0-2+deb13u1 ist, weil ältere Pakete das Profil bei der Erneuerung verlieren. Ungeprüft: ob die Option und das Profil auf dem Server ohne Freischaltung funktionieren, und wie oft der certbot-Timer läuft. Vor dem Produktivbetrieb `certbot renew --dry-run` ausführen.

```
scp config/setup.env root@neuer-server:/root/setup.env   # oder Datei von Hand anlegen
ssh root@neuer-server
curl -fsSLO https://raw.githubusercontent.com/CookieCr2nk/smtp-relay/<branch>/scripts/bootstrap.sh
bash bootstrap.sh /root/setup.env
```

`bootstrap.sh` prüft Debian 13 und Root, klont das Repo nach `/opt/smtp-relay`, legt `setup.env` mit Modus 0600 ab und ruft `install.sh` auf. Erneut ausführbar.

## Relay wechseln

Das Gateway ist austauschbar, weil alle Werte in `setup.env` stehen. Ablauf:

1. Neuen Server nach obiger Anleitung aufsetzen und mit Testmail prüfen (`scripts/test-mail.sh`). Mit der IP des neuen Servers testen, bevor DNS geändert wird.
2. Auf dem alten Server die Warteschlange leeren: `postqueue -p` zeigt Mails, `postqueue -f` versucht sie erneut zuzustellen. Bleiben Mails hängen, den alten Server laufen lassen, bis die Queue leer ist.
3. MX-Eintrag der Domain auf den neuen Server umstellen. Vorher TTL senken, damit die Umstellung schnell wirkt.
4. Nach der Umstellung den alten Server stoppen oder abbauen.

Soll nur der Ziel-Mailserver wechseln, reicht es, `UPSTREAM_HOST` in `setup.env` zu ändern und `sudo scripts/install.sh` auszuführen. Das Gateway selbst bleibt gleich.

## Was nicht im Git liegt

Diese Dinge müssen beim Umzug separat gesichert und übertragen werden:

- `config/setup.env`: enthält SASL-Passwörter, nur verschlüsselt übertragen, Modus 0600.
- SASL-Benutzerdatenbank `/etc/sasldb2`, wenn `OUTBOUND_ENABLE=yes`. Alternativ `OUTBOUND_SASL_USERS` in `setup.env` pflegen, dann legt `install.sh` die Benutzer neu an.
- Zertifikate unter `TLS_CERT_FILE` und `TLS_KEY_FILE`. Bei Let's Encrypt kann der neue Server selbst neue ausstellen.
- Die Warteschlange `/var/spool/postfix`. Sie bleibt auf dem alten Server, siehe Schritt 2.
