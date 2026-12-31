#!/usr/bin/env bash
# Stellt das Let's-Encrypt-Zertifikat für RELAY_HOSTNAME aus (standalone, Port 80 muss frei sein).
# Erneuerung übernimmt der certbot-Timer, der Deploy-Hook lädt Postfix neu.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="${1:-$ROOT/config/setup.env}"
set -a; . "$ENV_FILE"; set +a
[ "$(id -u)" -eq 0 ] || { echo "Als root ausführen" >&2; exit 1; }
[ -n "${LE_EMAIL:-}" ] || { echo "LE_EMAIL fehlt" >&2; exit 1; }

# Kurzlebiges Profil ist Pflicht: --required-profile lässt die Ausstellung scheitern, statt still auf das Standardprofil zu fallen.
# LE_CERTBOT_ARGS bewusst ohne Anführungszeichen, damit die Optionen getrennt übergeben werden.
certbot certonly --standalone --non-interactive --agree-tos \
  -m "$LE_EMAIL" -d "$RELAY_HOSTNAME" --required-profile shortlived ${LE_CERTBOT_ARGS:-}
systemctl is-enabled certbot.timer >/dev/null 2>&1 && echo "Erneuerung: certbot.timer aktiv" || echo "WARNUNG: certbot.timer nicht aktiv, Erneuerung prüfen"
