#!/usr/bin/env bash
# Frischer Debian-13-Server -> laufendes Gateway in einem Schritt.
# Aufruf als root:  ./bootstrap.sh /pfad/zur/setup.env
# Optional: REPO_URL, REPO_BRANCH, TARGET_DIR (Standard: /opt/smtp-relay)
set -euo pipefail

ENV_SRC="${1:?Pfad zur setup.env angeben}"
REPO_URL="${REPO_URL:-https://github.com/CookieCr2nk/smtp-relay.git}"
TARGET_DIR="${TARGET_DIR:-/opt/smtp-relay}"

[ "$(id -u)" -eq 0 ] || { echo "Als root ausführen" >&2; exit 1; }
[ -f "$ENV_SRC" ] || { echo "Datei nicht gefunden: $ENV_SRC" >&2; exit 1; }
. /etc/os-release
[ "${VERSION_ID:-}" = "13" ] || { echo "Nur Debian 13 wird unterstützt, gefunden: ${VERSION_ID:-unbekannt}" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq git ca-certificates

if [ -d "$TARGET_DIR/.git" ]; then
  git -C "$TARGET_DIR" pull --ff-only
else
  if [ -n "${REPO_BRANCH:-}" ]; then
    git clone --branch "$REPO_BRANCH" "$REPO_URL" "$TARGET_DIR"
  else
    git clone "$REPO_URL" "$TARGET_DIR"
  fi
fi

install -m 0600 "$ENV_SRC" "$TARGET_DIR/config/setup.env"
exec "$TARGET_DIR/scripts/install.sh"
