#!/usr/bin/env bash
# Startet die Browser-Tests von Monitoring & Controlling gegen einen Wegwerf-Stapel der Testumgebung.
#
# Voraussetzung: ein mit --keep gestarteter Stapel, z. B.
#   test-env/scripts/test-variant.sh redmine_monitoring_controlling <worktree> --keep --slot 6 --out /tmp/x.json
# (Adresse http://127.0.0.1:<13000 + 10*Slot>; Abbau: test-env/scripts/test-variant.sh --down 6).
#
#   test/browser/run.sh [--slot N] [--testenv <pfad zu test-env>] [--no-seed] [--only <Teil des Testnamens>] [Datei.mjs ...]
#
# Ohne Dateiangabe laufen alle test/browser/mc_ui_*.mjs nacheinander. Das Skript
#  1. legt die synthetische Testwelt im Stapel an (support/seed_world.rb per Rails-Runner im Container des
#     Slots; wiederholbar, es entsteht nichts doppelt),
#  2. startet je Datei "node <datei> --base http://127.0.0.1:<Port> --accounts <test-accounts.yml> --tools <tools>".
# Es spricht ausschliesslich 127.0.0.1 an; Zugangsdaten stehen nur in der Kontendatei, nicht hier.
# Rueckgabewert: 0 alles ok, 1 mindestens ein Test nicht ok, 2 falscher Aufruf/Stapel fehlt.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SLOT=6
SEED=1
ONLY=()
TESTENV="${TESTENV:-}"
FILES=()
while [ $# -gt 0 ]; do
  case "$1" in
    --slot) SLOT="$2"; shift 2 ;;
    --testenv) TESTENV="$2"; shift 2 ;;
    --no-seed) SEED=0; shift ;;
    --only) ONLY=(--only "$2"); shift 2 ;;
    -h|--help) sed -n '2,16p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) FILES+=("$1"); shift ;;
  esac
done

if [ -z "$TESTENV" ]; then
  # Worktree liegt unter <repo>/worktrees/monitoring-controlling, die Testumgebung unter <repo>/test-env
  TESTENV="$(cd "$HERE/../../../.." 2>/dev/null && pwd)/test-env"
fi
[ -d "$TESTENV/tools/node_modules/playwright" ] || { echo "test-env nicht gefunden: $TESTENV (--testenv angeben)" >&2; exit 2; }
case "$SLOT" in 3|4|5|6|7|8|9) ;; *) echo "Slot muss 3..9 sein" >&2; exit 2 ;; esac

PORT=$((13000 + 10 * SLOT))
BASE="http://127.0.0.1:$PORT"
CONTAINER="redmine-unify-tv${SLOT}-redmine-a-1"
ACCOUNTS="$TESTENV/seed/test-accounts.yml"
export PATH="/opt/homebrew/bin:$PATH"

curl -s -o /dev/null --max-time 10 "$BASE/login" || { echo "Kein Stapel unter $BASE (Slot $SLOT mit --keep starten)" >&2; exit 2; }

if [ "$SEED" = 1 ]; then
  echo "# Testwelt anlegen ($CONTAINER)"
  docker exec -i "$CONTAINER" bash -lc 'cd /usr/src/redmine && bin/rails runner -' < "$HERE/support/seed_world.rb" 2>&1 \
    | grep -v 'ostruct\|Gemfile or gemspec' || true
fi

[ ${#FILES[@]} -gt 0 ] || FILES=("$HERE"/mc_ui_*.mjs)
rc=0
for f in "${FILES[@]}"; do
  echo "# Datei $(basename "$f")"
  node "$f" --base "$BASE" --accounts "$ACCOUNTS" --tools "$TESTENV/tools" ${ONLY[@]+"${ONLY[@]}"} || rc=1
done
exit $rc
