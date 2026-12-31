#!/usr/bin/env bash
# Installiert oder aktualisiert Postfix und rspamd auf Debian 13. Idempotent.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${1:-$ROOT/config/setup.env}"
"$ROOT/scripts/render.sh" "$ENV_FILE"

[ "$(id -u)" -eq 0 ] || { echo "Als root ausführen" >&2; exit 1; }
set -a; . "$ENV_FILE"; set +a

# Postfix startet nicht ohne Zertifikate, deshalb vorher prüfen
for f in "$TLS_CERT_FILE" "$TLS_KEY_FILE"; do
  [ -r "$f" ] || { echo "Zertifikat fehlt oder nicht lesbar: $f (zuerst anlegen, z. B. certbot)" >&2; exit 1; }
done

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq postfix sasl2-bin libsasl2-modules swaks curl gnupg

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
