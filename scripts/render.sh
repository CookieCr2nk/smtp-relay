#!/usr/bin/env bash
# Erzeugt build/ aus den Vorlagen und config/setup.env.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${1:-$ROOT/config/setup.env}"
[ -f "$ENV_FILE" ] || { echo "Fehlt: $ENV_FILE (Vorlage: config/setup.env.example)" >&2; exit 1; }

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

REQUIRED="RELAY_HOSTNAME RELAY_DOMAINS UPSTREAM_HOST UPSTREAM_PORT UPSTREAM_TLS TLS_CERT_FILE TLS_KEY_FILE TRUSTED_NETWORKS MESSAGE_SIZE_LIMIT RATE_LIMIT_PER_CLIENT OUTBOUND_ENABLE RSPAMD_MILTER_SOCKET SPAM_REJECT_SCORE SPAM_ADD_HEADER_SCORE SPAM_GREYLIST_SCORE"
for v in $REQUIRED; do
  [ -n "${!v:-}" ] || { echo "Variable fehlt oder leer: $v" >&2; exit 1; }
done
case "$UPSTREAM_TLS" in none|may|encrypt) ;; *) echo "UPSTREAM_TLS muss none, may oder encrypt sein" >&2; exit 1;; esac
case "$OUTBOUND_ENABLE" in yes|no) ;; *) echo "OUTBOUND_ENABLE muss yes oder no sein" >&2; exit 1;; esac

# Abgeleitete Werte
RELAY_DOMAINS_LIST="$(echo "$RELAY_DOMAINS" | tr ',' ' ' | xargs)"
if [ "$OUTBOUND_ENABLE" = "yes" ]; then
  SASL_ENABLE=yes
  SASL_RESTRICTION=", permit_sasl_authenticated"
else
  SASL_ENABLE=no
  SASL_RESTRICTION=""
fi
export RELAY_DOMAINS_LIST SASL_ENABLE SASL_RESTRICTION

OUT="$ROOT/build"
rm -rf "$OUT"
mkdir -p "$OUT/postfix" "$OUT/rspamd/local.d"

# Platzhalter ${NAME} in den Vorlagen durch Variablenwerte ersetzen (ohne envsubst)
render_file() {
  local src="$1" dst="$2" content name
  content="$(cat "$src")"
  for name in $TEMPLATE_VARS; do
    content="${content//\$\{$name\}/${!name}}"
  done
  printf '%s\n' "$content" > "$dst"
}
TEMPLATE_VARS="RELAY_HOSTNAME RELAY_DOMAINS_LIST TRUSTED_NETWORKS MESSAGE_SIZE_LIMIT RATE_LIMIT_PER_CLIENT TLS_CERT_FILE TLS_KEY_FILE UPSTREAM_TLS RSPAMD_MILTER_SOCKET SASL_ENABLE SASL_RESTRICTION SPAM_REJECT_SCORE SPAM_ADD_HEADER_SCORE SPAM_GREYLIST_SCORE"
render_file "$ROOT/templates/postfix/main.cf.tmpl" "$OUT/postfix/main.cf"
render_file "$ROOT/templates/rspamd/local.d/actions.conf.tmpl" "$OUT/rspamd/local.d/actions.conf"

# Transport: jede Empfängerdomain geht an den Zielserver
: > "$OUT/postfix/transport"
for d in $RELAY_DOMAINS_LIST; do
  echo "$d smtp:[$UPSTREAM_HOST]:$UPSTREAM_PORT" >> "$OUT/postfix/transport"
done

echo "Gerendert nach $OUT"
