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

# Selective VTIMEZONE retention.
cat > "$WORK_DIR/in.ics" <<'EOF'
BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VTIMEZONE
TZID:Europe/Zurich
X-LIC-LOCATION:Europe/Zurich
BEGIN:DAYLIGHT
DTSTART:19700329T020000
TZOFFSETFROM:+0100
TZOFFSETTO:+0200
TZNAME:CEST
X-NOISE:1
END:DAYLIGHT
END:VTIMEZONE
BEGIN:VTIMEZONE
TZID:America/New_York
END:VTIMEZONE
BEGIN:VEVENT
UID:1
DTSTART;TZID=Europe/Zurich:20261220T100000
SUMMARY:Zurich
END:VEVENT
END:VCALENDAR
EOF

STDERR="$("$SCRIPT" --stdout "$WORK_DIR/in.ics" 2>&1 > "$WORK_DIR/out.ics")" || fail "exit $?"
grep -q '^TZID:Europe/Zurich' "$WORK_DIR/out.ics" || fail "referenced timezone dropped"
grep -q 'America/New_York' "$WORK_DIR/out.ics" && fail "unreferenced timezone kept"
grep -q 'X-LIC-LOCATION' "$WORK_DIR/out.ics" && fail "X- inside VTIMEZONE kept"
grep -q 'X-NOISE' "$WORK_DIR/out.ics" && fail "X- inside DAYLIGHT kept"
grep -q '^TZNAME:CEST' "$WORK_DIR/out.ics" || fail "DAYLIGHT fields dropped"
echo "$STDERR" | grep -q "dropped unreferenced VTIMEZONE: America/New_York" || fail "missing drop notice, got: $STDERR"

STDERR="$("$SCRIPT" --stdout --keep all-timezones "$WORK_DIR/in.ics" 2>&1 > "$WORK_DIR/all.ics")" || fail "exit $?"
grep -q 'America/New_York' "$WORK_DIR/all.ics" || fail "all-timezones did not keep unreferenced timezone"
echo "$STDERR" | grep -q "dropped unreferenced" && fail "drop notice with all-timezones"

cat > "$WORK_DIR/missing.ics" <<'EOF'
BEGIN:VCALENDAR
BEGIN:VEVENT
DTSTART;TZID=Europe/Zurich:20261220T100000
SUMMARY:Missing
END:VEVENT
END:VCALENDAR
EOF
STDERR="$("$SCRIPT" --stdout "$WORK_DIR/missing.ics" 2>&1 > /dev/null)" || fail "exit $?"
echo "$STDERR" | grep -q "no VTIMEZONE definition" || fail "missing definition not reported, got: $STDERR"

# TZID only on a dropped property is not a reference
cat > "$WORK_DIR/dropped.ics" <<'EOF'
BEGIN:VCALENDAR
BEGIN:VTIMEZONE
TZID:Europe/Zurich
END:VTIMEZONE
BEGIN:VEVENT
X-CUSTOM;TZID=Europe/Zurich:1
DTSTART:20261220T090000Z
SUMMARY:Removed reference
END:VEVENT
END:VCALENDAR
EOF
"$SCRIPT" --stdout "$WORK_DIR/dropped.ics" > "$WORK_DIR/dropped.out" 2>/dev/null || fail "exit $?"
grep -q 'VTIMEZONE' "$WORK_DIR/dropped.out" && fail "VTIMEZONE kept for a dropped property"

echo "PASS: $(basename "$0")"
