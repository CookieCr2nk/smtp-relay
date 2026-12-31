#!/usr/bin/env bash
# Installiert oder aktualisiert Postfix und rspamd auf Debian 13. Idempotent.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${1:-$ROOT/config/setup.env}"
"$ROOT/scripts/render.sh" "$ENV_FILE"

[ "$(id -u)" -eq 0 ] || { echo "Als root ausführen" >&2; exit 1; }
set -a; . "$ENV_FILE"; set +a

# Ohne LE_ENABLE müssen die Zertifikatsdateien schon liegen (Postfix startet sonst nicht)
if [ "$LE_ENABLE" != "yes" ]; then
  for f in "$TLS_CERT_FILE" "$TLS_KEY_FILE"; do
    [ -r "$f" ] || { echo "Zertifikat fehlt oder nicht lesbar: $f (LE_ENABLE=yes setzen oder anlegen)" >&2; exit 1; }
  done
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq postfix sasl2-bin libsasl2-modules swaks curl gnupg
if [ "$LE_ENABLE" = "yes" ]; then
  apt-get install -y -qq certbot
  # Ältere 4.0.0-Pakete speichern das Profil bei der Erneuerung nicht. Mindestversion prüfen.
  CERTBOT_VER="$(dpkg-query -W -f='${Version}' certbot)"
  dpkg --compare-versions "$CERTBOT_VER" ge "4.0.0-2+deb13u1" || {
    echo "certbot $CERTBOT_VER ist zu alt für kurzlebige Zertifikate. Mindestens 4.0.0-2+deb13u1 nötig (apt-get upgrade)." >&2
    exit 1
  }
  # Nach jeder Erneuerung Postfix und rspamd neu laden, damit das neue Zertifikat greift
  install -d -m 0755 /etc/letsencrypt/renewal-hooks/deploy
  printf '#!/bin/sh\nsystemctl reload postfix rspamd\n' > /etc/letsencrypt/renewal-hooks/deploy/smtp-relay.sh
  chmod 0755 /etc/letsencrypt/renewal-hooks/deploy/smtp-relay.sh
  if [ ! -r "$TLS_CERT_FILE" ]; then
    "$ROOT/scripts/cert.sh" "$ENV_FILE"
  fi
  for f in "$TLS_CERT_FILE" "$TLS_KEY_FILE"; do
    [ -r "$f" ] || { echo "Zertifikat fehlt nach certbot: $f" >&2; exit 1; }
  done
fi

# rspamd aus dem offiziellen Repo (Debian-Paket wird vom Projekt nicht unterstützt)
. /etc/os-release
RSPAMD_LIST="deb [signed-by=/etc/apt/keyrings/rspamd.gpg] http://rspamd.com/apt-stable/ $VERSION_CODENAME main"
install -d -m 0755 /etc/apt/keyrings
if [ ! -s /etc/apt/keyrings/rspamd.gpg ]; then
  curl -fsSL https://rspamd.com/apt-stable/gpg.key | gpg --dearmor > /etc/apt/keyrings/rspamd.gpg
fi
if [ "$(cat /etc/apt/sources.list.d/rspamd.list 2>/dev/null)" != "$RSPAMD_LIST" ]; then
  echo "$RSPAMD_LIST" > /etc/apt/sources.list.d/rspamd.list
  apt-get update -qq
fi
apt-get install -y -qq --no-install-recommends rspamd

B="$ROOT/build"
install -m 0644 "$B/postfix/main.cf" /etc/postfix/main.cf
install -m 0644 "$B/postfix/transport" /etc/postfix/transport
postmap /etc/postfix/transport

install -m 0644 "$B/rspamd/local.d/actions.conf" /etc/rspamd/local.d/actions.conf

if [ "$OUTBOUND_ENABLE" = "yes" ]; then
  # Submission (587) nur mit TLS und Login. Absender müssen in OUTBOUND_RELAY_DOMAINS liegen.
  install -m 0644 "$B/postfix/outbound_senders" /etc/postfix/outbound_senders
  postmap /etc/postfix/outbound_senders
  postconf -M "submission/inet=submission inet n - y - - smtpd"
  postconf -P "submission/inet/syslog_name=postfix/submission"
  postconf -P "submission/inet/smtpd_tls_security_level=encrypt"
  postconf -P "submission/inet/smtpd_sasl_auth_enable=yes"
  postconf -P "submission/inet/smtpd_recipient_restrictions=permit_sasl_authenticated,reject"
  postconf -P "submission/inet/smtpd_sender_restrictions=check_sender_access hash:/etc/postfix/outbound_senders, reject"
  postconf -P "submission/inet/milter_macro_daemon_name=ORIGINATING"

  # OUTBOUND_SASL_USERS="user:passwort,user2:passwort2"
  IFS=',' read -ra PAIRS <<< "$OUTBOUND_SASL_USERS"
  for pair in "${PAIRS[@]}"; do
    [ -n "$pair" ] || continue
    u="${pair%%:*}"; p="${pair#*:}"
    echo "$p" | saslpasswd2 -p -c -u "$RELAY_HOSTNAME" "$u"
  done
fi

postfix check
systemctl enable --now rspamd postfix
systemctl reload rspamd postfix
echo "Installation abgeschlossen."
