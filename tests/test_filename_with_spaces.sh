#!/bin/bash
# Verifies that cleanup.sh handles file names containing spaces.

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

ICS_FILE="$WORK_DIR/Mein Kalender.ics"
printf 'BEGIN:VCALENDAR\r\nX-WR-CALNAME:Test\r\nBEGIN:VEVENT\r\nUID:42\r\nSUMMARY:Meeting\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n' > "$ICS_FILE"

"$SCRIPT" "$ICS_FILE" || fail "cleanup.sh exited with $?"

ls "$WORK_DIR"/Mein\ Kalender.ics.*.backup > /dev/null 2>&1 || fail "no backup created"
grep -q '^X-WR-CALNAME' "$ICS_FILE" && fail "X- property not removed"
grep -q '^UID:' "$ICS_FILE" || fail "UID removed by default"
grep -q '^SUMMARY:Meeting' "$ICS_FILE" || fail "SUMMARY missing"

"$SCRIPT" "$WORK_DIR/does not exist.ics" 2> /dev/null && fail "missing file not rejected"

echo "PASS: $(basename "$0")"
