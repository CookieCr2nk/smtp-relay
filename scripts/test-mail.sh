#!/usr/bin/env bash
# Testmail über das Gateway. Aufruf: test-mail.sh <absender> <empfänger> [host] [port]
set -euo pipefail
FROM="${1:?Absender fehlt}"; TO="${2:?Empfänger fehlt}"
HOST="${3:-127.0.0.1}"; PORT="${4:-25}"
swaks --server "$HOST" --port "$PORT" --from "$FROM" --to "$TO" \
  --header "Subject: smtp-relay Testmail" --body "Testmail $(date -u +%FT%TZ)"
echo "Logs prüfen: journalctl -u postfix -u rspamd --since '5 min ago'"
