#!/bin/bash
# Verifies that cleanup.sh removes folded properties completely and refolds long lines.

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

unfold() {
  perl -0777 -pe 's/\r?\n[ \t]//g' "$1"
}

# "DESCRIPTION:" plus 62 characters puts the 2-byte "ü" across the 75-octet fold boundary
LONG_DESCRIPTION="$(printf 'a%.0s' {1..62})ü and enough text after it to need a second fold as well, äöü éèà"

ICS_FILE="$WORK_DIR/calendar.ics"
printf '%s\r\n' \
  'BEGIN:VCALENDAR' \
  'X-WR-CALNAME:My Calendar with a very long name that continues' \
  '  onto the next folded line' \
  'BEGIN:VEVENT' \
  'UID:040000008200E00074C5B7101A82E00800000000' \
  ' 1234567890ABCDEF' \
  'DESCRIPTION:Notes that continue' \
  '  X-NOT-A-PROPERTY but part of the description' \
  "DESCRIPTION:$LONG_DESCRIPTION" \
  'SUMMARY:Meeting' \
  'END:VEVENT' \
  'END:VCALENDAR' > "$ICS_FILE"

"$SCRIPT" "$ICS_FILE" || fail "cleanup.sh exited with $?"

grep -q 'onto the next folded line' "$ICS_FILE" && fail "continuation of X- property left over"
unfold "$ICS_FILE" | grep -q '^UID:040000008200E00074C5B7101A82E008000000001234567890ABCDEF' \
  || fail "folded UID not preserved"
unfold "$ICS_FILE" | grep -q '^DESCRIPTION:Notes that continue X-NOT-A-PROPERTY but part of the description' \
  || fail "folded DESCRIPTION damaged"
unfold "$ICS_FILE" | grep -qF "DESCRIPTION:$LONG_DESCRIPTION" || fail "long DESCRIPTION not preserved"
grep -q '^SUMMARY:Meeting' "$ICS_FILE" || fail "SUMMARY missing"

perl -ne 's/\r?\n\z//; exit 1 if length($_) > 75' "$ICS_FILE" || fail "line longer than 75 octets"
perl -MEncode -ne 'Encode::decode("UTF-8", $_, Encode::FB_CROAK)' "$ICS_FILE" 2> /dev/null \
  || fail "multi-byte character split by folding"

echo "PASS: $(basename "$0")"
