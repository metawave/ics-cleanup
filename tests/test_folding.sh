#!/bin/bash
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $(basename "$0"): $1" >&2
  exit 1
}

unfold() {
  perl -0777 -pe 's/\r?\n[ \t]//g' "$1"
}

# Unfolding before parsing and UTF-8-safe refolding, CRLF and LF.
LONG="$(printf 'a%.0s' {1..62})ü and enough text after it to need a second fold as well, äöü éèà"

for EOL in crlf lf; do
  FILE="$WORK_DIR/$EOL.ics"
  if [ "$EOL" = crlf ]; then NL='\r\n'; else NL='\n'; fi
  printf "BEGIN:VCALENDAR$NL""VERSION:2.0$NL""BEGIN:VEVENT$NL""UID:040000008200E00074C5B7101A82E00800000000$NL"" 1234567890ABCDEF$NL""SUMMARY:$LONG$NL""X-WR-CALNAME:My Calendar with a very long name that continues$NL""  onto the next folded line$NL""END:VEVENT$NL""END:VCALENDAR$NL" > "$FILE"
  "$SCRIPT" --stdout "$FILE" > "$WORK_DIR/$EOL.out" || fail "$EOL exit $?"
  grep -q 'onto the next folded line' "$WORK_DIR/$EOL.out" && fail "$EOL continuation of dropped property left over"
  unfold "$WORK_DIR/$EOL.out" | grep -q '^UID:040000008200E00074C5B7101A82E008000000001234567890ABCDEF' || fail "$EOL folded UID not preserved"
  unfold "$WORK_DIR/$EOL.out" | grep -qF "SUMMARY:$LONG" || fail "$EOL long SUMMARY damaged"
  perl -ne 's/\r?\n\z//; exit 1 if length($_) > 75' "$WORK_DIR/$EOL.out" || fail "$EOL line longer than 75 octets"
  perl -MEncode -ne 'Encode::decode("UTF-8", $_, Encode::FB_CROAK)' "$WORK_DIR/$EOL.out" 2>/dev/null || fail "$EOL multi-byte character split"
  if [ "$EOL" = crlf ]; then
    grep -q "$(printf '\r')" "$WORK_DIR/$EOL.out" || fail "CRLF not preserved"
    perl -ne 'exit 1 unless /\r\n\z/' "$WORK_DIR/$EOL.out" || fail "CRLF output has a bare LF"
  else
    grep -q "$(printf '\r')" "$WORK_DIR/$EOL.out" && fail "LF file gained CR"
  fi
done

# Folded TZID parameter
printf 'BEGIN:VCALENDAR\nBEGIN:VTIMEZONE\nTZID:Europe/Zurich\nEND:VTIMEZONE\nBEGIN:VEVENT\nDTSTART;TZ\n ID=Europe/Zurich:20261220T100000\nSUMMARY:Folded\nEND:VEVENT\nEND:VCALENDAR\n' > "$WORK_DIR/folded_tzid.ics"
"$SCRIPT" --stdout "$WORK_DIR/folded_tzid.ics" > "$WORK_DIR/folded_tzid.out" 2>/dev/null || fail "folded tzid exit $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/folded_tzid.out" || fail "folded TZID not recognized"

echo "PASS: $(basename "$0")"
