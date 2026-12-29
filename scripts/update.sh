#!/usr/bin/env bash
# Holt den aktuellen Stand aus Git und wendet ihn an.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
git pull --ff-only
exec "$ROOT/scripts/install.sh" "$@"
