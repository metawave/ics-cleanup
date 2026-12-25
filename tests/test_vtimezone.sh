#!/bin/bash
# Verifies that VTIMEZONE is kept while TZID references remain (issue #7).

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

VTIMEZONE='BEGIN:VTIMEZONE
TZID:Europe/Zurich
BEGIN:STANDARD
DTSTART:19701025T030000
TZOFFSETFROM:+0200
TZOFFSETTO:+0100
END:STANDARD
END:VTIMEZONE
'

# VTIMEZONE with TZID references: block must be kept
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
UID:1
DTSTART;TZID=Europe/Zurich:20261220T100000
DTEND;TZID=Europe/Zurich:20261220T110000
SUMMARY:With TZID
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/with_tzid.ics"
STDERR="$("$SCRIPT" "$WORK_DIR/with_tzid.ics" 2>&1 >/dev/null)" || fail "cleanup.sh exited with $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/with_tzid.ics" || fail "VTIMEZONE removed although TZID is referenced"
grep -q '^END:VTIMEZONE' "$WORK_DIR/with_tzid.ics" || fail "END:VTIMEZONE missing"
grep -q '^TZID:Europe/Zurich' "$WORK_DIR/with_tzid.ics" || fail "TZID definition missing"
grep -q '^DTSTART;TZID=Europe/Zurich:20261220T100000' "$WORK_DIR/with_tzid.ics" || fail "DTSTART missing"
echo "$STDERR" | grep -q "Keeping VTIMEZONE" || fail "no notice on stderr, got: $STDERR"
[ "$(echo "$STDERR" | grep -c "Keeping VTIMEZONE")" -eq 1 ] || fail "notice not printed exactly once"
grep -q '^UID:' "$WORK_DIR/with_tzid.ics" || fail "UID removed by default"

# VTIMEZONE without TZID references: block must be removed, no notice
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
UID:2
DTSTART:20261220T090000Z
DTEND:20261220T100000Z
SUMMARY:UTC
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/without_tzid.ics"
STDERR="$("$SCRIPT" "$WORK_DIR/without_tzid.ics" 2>&1 >/dev/null)" || fail "cleanup.sh exited with $?"
grep -q 'VTIMEZONE' "$WORK_DIR/without_tzid.ics" && fail "unreferenced VTIMEZONE not removed"
grep -q '^TZOFFSETFROM' "$WORK_DIR/without_tzid.ics" && fail "VTIMEZONE content left behind"
echo "$STDERR" | grep -q "Keeping VTIMEZONE" && fail "notice printed although VTIMEZONE was removed"
grep -q '^SUMMARY:UTC' "$WORK_DIR/without_tzid.ics" || fail "SUMMARY missing"

# TZID reference only on a property that is removed: block must be removed
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
X-CUSTOM;TZID=Europe/Zurich:1
DTSTART:20261220T090000Z
SUMMARY:Removed reference
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/removed_ref.ics"
"$SCRIPT" "$WORK_DIR/removed_ref.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q 'VTIMEZONE' "$WORK_DIR/removed_ref.ics" && fail "VTIMEZONE kept although the only TZID reference was removed"

# Lowercase tzid parameter and TZID among several parameters
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
dtstart;tzid=Europe/Zurich:20261220T100000
SUMMARY:Lower
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/lower_tzid.ics"
"$SCRIPT" "$WORK_DIR/lower_tzid.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/lower_tzid.ics" || fail "VTIMEZONE removed although lowercase tzid is referenced"

printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
DTSTART;VALUE=DATE-TIME;TZID=Europe/Zurich:20261220T100000
SUMMARY:Multi param
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/multi_param.ics"
"$SCRIPT" "$WORK_DIR/multi_param.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/multi_param.ics" || fail "VTIMEZONE removed although TZID follows another parameter"

# TZID parameter split by line folding
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
DTSTART;TZ
 ID=Europe/Zurich:20261220T100000
SUMMARY:Folded
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/folded_tzid.ics"
"$SCRIPT" "$WORK_DIR/folded_tzid.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/folded_tzid.ics" || fail "VTIMEZONE removed although a folded TZID is referenced"

# TZID in a property value is not a reference
printf "BEGIN:VCALENDAR
$VTIMEZONE""BEGIN:VEVENT
DTSTART:20261220T090000Z
DESCRIPTION:see;TZID=nothing
SUMMARY:Value
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/value_tzid.ics"
"$SCRIPT" "$WORK_DIR/value_tzid.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q 'VTIMEZONE' "$WORK_DIR/value_tzid.ics" && fail "VTIMEZONE kept because of TZID= in a value"
grep -q '^DESCRIPTION:see;TZID=nothing' "$WORK_DIR/value_tzid.ics" || fail "DESCRIPTION missing"

# LF line endings
printf "BEGIN:VCALENDAR
BEGIN:VTIMEZONE
TZID:Europe/Zurich
END:VTIMEZONE
BEGIN:VEVENT
DTSTART;TZID=Europe/Zurich:20261220T100000
SUMMARY:LF
END:VEVENT
END:VCALENDAR
" > "$WORK_DIR/lf_tzid.ics"
"$SCRIPT" "$WORK_DIR/lf_tzid.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
grep -q '^BEGIN:VTIMEZONE' "$WORK_DIR/lf_tzid.ics" || fail "VTIMEZONE removed in LF file although TZID is referenced"

echo "PASS: $(basename "$0")"
