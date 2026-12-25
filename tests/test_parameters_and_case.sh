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

# Case-insensitive names, parameters, quoted TZID, and TZID inside values.
ZURICH='BEGIN:VTIMEZONE
TZID:Europe/Zurich
BEGIN:STANDARD
DTSTART:19701025T030000
TZOFFSETFROM:+0200
TZOFFSETTO:+0100
END:STANDARD
END:VTIMEZONE
'
BERLIN='BEGIN:VTIMEZONE
TZID:Europe/Berlin
END:VTIMEZONE
'

printf "BEGIN:VCALENDAR\n$ZURICH$BERLIN""BEGIN:VEVENT\ndtstart;tzid=\"Europe/Zurich\":20261220T100000\nsummary:Lower\nuid;X-P:1\nEND:VEVENT\nEND:VCALENDAR\n" > "$WORK_DIR/quoted.ics"
"$SCRIPT" --stdout "$WORK_DIR/quoted.ics" > "$WORK_DIR/quoted.out" 2>/dev/null || fail "exit $?"
grep -q '^TZID:Europe/Zurich' "$WORK_DIR/quoted.out" || fail "quoted TZID reference lost its VTIMEZONE"
grep -q 'Europe/Berlin' "$WORK_DIR/quoted.out" && fail "unreferenced Berlin kept"
grep -q '^dtstart;tzid="Europe/Zurich"' "$WORK_DIR/quoted.out" || fail "original casing/parameters rewritten"
grep -q '^uid;X-P:1' "$WORK_DIR/quoted.out" || fail "lowercase uid with parameter dropped"
grep -q '^summary:Lower' "$WORK_DIR/quoted.out" || fail "lowercase summary dropped"

printf "BEGIN:VCALENDAR\n$ZURICH""BEGIN:VEVENT\nDTSTART:20261220T090000Z\nSUMMARY:see;TZID=Europe/Zurich\nEND:VEVENT\nEND:VCALENDAR\n" > "$WORK_DIR/value.ics"
"$SCRIPT" --stdout "$WORK_DIR/value.ics" > "$WORK_DIR/value.out" 2>/dev/null || fail "exit $?"
grep -q 'VTIMEZONE' "$WORK_DIR/value.out" && fail "TZID= in a value counted as a reference"

printf "BEGIN:VCALENDAR\n$ZURICH""BEGIN:VEVENT\nSUMMARY;X-NOTE=\"a;TZID=Europe/Zurich\":Hello\nDTSTART:20261220T090000Z\nEND:VEVENT\nEND:VCALENDAR\n" > "$WORK_DIR/quotedparam.ics"
"$SCRIPT" --stdout "$WORK_DIR/quotedparam.ics" > "$WORK_DIR/quotedparam.out" 2>/dev/null || fail "exit $?"
grep -q 'VTIMEZONE' "$WORK_DIR/quotedparam.out" && fail "TZID= inside a quoted parameter counted as a reference"

printf "BEGIN:VCALENDAR\n$ZURICH""BEGIN:VEVENT\nDTSTART;VALUE=DATE-TIME;TZID=Europe/Zurich:20261220T100000\nSUMMARY:Multi\nEND:VEVENT\nEND:VCALENDAR\n" > "$WORK_DIR/multi.ics"
"$SCRIPT" --stdout "$WORK_DIR/multi.ics" > "$WORK_DIR/multi.out" 2>/dev/null || fail "exit $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/multi.out" || fail "TZID after another parameter not recognized"

echo "PASS: $(basename "$0")"
