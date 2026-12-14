#!/bin/zsh
# Run one heavy job (build, test, CI, simulator capture) at a time across all sessions.
# Usage: tools/heavy.sh <command> [args...]
# Waits for the machine-wide lock, then runs the command. Cools down between jobs.
set -u
LOCK=/tmp/cal-heavy.lock
print -u2 "[heavy] waiting for lock ($LOCK)…"
exec lockf -t 7200 "$LOCK" zsh -c '
  print -u2 "[heavy] lock acquired: $*"
  "$@"; rc=$?
  # Shut down every Cal simulator this job may have left booted, except "Cal iCloud" (the owner signs
  # in to iCloud there for tools/cloudkit/init-schema.sh; shutting it mid-sign-in would lose that).
  xcrun simctl list devices | grep "(Booted)" | grep -E "^ *Cal " | grep -v "^ *Cal iCloud " | grep -oE "[0-9A-F-]{36}" | xargs -n1 xcrun simctl shutdown 2>/dev/null
  exit $rc
' heavy "$@"
