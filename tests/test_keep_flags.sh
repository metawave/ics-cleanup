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

# --keep groups, --keep-prop, and --drop-prop.
cat > "$WORK_DIR/in.ics" <<'EOF'
BEGIN:VCALENDAR
VERSION:2.0
PRODID:-//Example//EN
METHOD:PUBLISH
CALSCALE:GREGORIAN
X-WR-CALNAME:Name
X-WR-CALDESC:Desc
BEGIN:VEVENT
UID:1
DTSTAMP:20261201T000000Z
SUMMARY:Meeting
DESCRIPTION:Notes
LOCATION:Room
GEO:1;2
ORGANIZER:mailto:a@example.com
ATTENDEE:mailto:b@example.com
CONFERENCE:https://meet.example/x
X-APPLE-STRUCTURED-LOCATION:geo:1,2
X-CUSTOM:1
BEGIN:VALARM
ACTION:DISPLAY
TRIGGER:-PT15M
DESCRIPTION:Alarm
X-ALARM:1
END:VALARM
END:VEVENT
BEGIN:VTODO
UID:t
DTSTAMP:20261201T000000Z
SUMMARY:Todo
DUE:20261221T100000Z
DESCRIPTION:Todo notes
END:VTODO
END:VCALENDAR
EOF

run() {
  "$SCRIPT" --stdout "$@" "$WORK_DIR/in.ics" > "$WORK_DIR/out.ics" 2>/dev/null || fail "exit $? for $*"
}

run --keep alarms
grep -q '^BEGIN:VALARM' "$WORK_DIR/out.ics" || fail "alarms not kept"
grep -q '^TRIGGER:-PT15M' "$WORK_DIR/out.ics" || fail "alarm trigger missing"
grep -q 'X-ALARM' "$WORK_DIR/out.ics" && fail "X- inside alarm kept"

run --keep attendees
grep -q '^ORGANIZER:' "$WORK_DIR/out.ics" || fail "organizer missing"
grep -q '^ATTENDEE:' "$WORK_DIR/out.ics" || fail "attendee missing"

run --keep description
grep -q '^DESCRIPTION:Notes' "$WORK_DIR/out.ics" || fail "description missing"

run --keep location
grep -q '^LOCATION:Room' "$WORK_DIR/out.ics" || fail "location missing"
grep -q '^GEO:' "$WORK_DIR/out.ics" || fail "geo missing"

run --keep calname
grep -q '^X-WR-CALNAME:Name' "$WORK_DIR/out.ics" || fail "calname missing"
grep -q '^X-WR-CALDESC:Desc' "$WORK_DIR/out.ics" || fail "caldesc missing"

run --keep method
grep -q '^METHOD:PUBLISH' "$WORK_DIR/out.ics" || fail "method missing"
grep -q '^CALSCALE:GREGORIAN' "$WORK_DIR/out.ics" || fail "calscale missing"

run --keep todos
grep -q '^BEGIN:VTODO' "$WORK_DIR/out.ics" || fail "todo missing"
grep -q '^DUE:' "$WORK_DIR/out.ics" || fail "due missing"
grep -q '^DESCRIPTION:Todo notes' "$WORK_DIR/out.ics" && fail "todo description kept without --keep description"

run --keep todos --keep description
grep -q '^DESCRIPTION:Todo notes' "$WORK_DIR/out.ics" || fail "todo description missing with --keep description"

run --keep x-props
grep -q '^X-CUSTOM:1' "$WORK_DIR/out.ics" || fail "x-props missing"
grep -q '^X-WR-CALNAME' "$WORK_DIR/out.ics" || fail "calendar X- missing with x-props"

run --keep description,location --keep attendees
grep -q '^DESCRIPTION:Notes' "$WORK_DIR/out.ics" || fail "comma-separated description missing"
grep -q '^LOCATION:Room' "$WORK_DIR/out.ics" || fail "comma-separated location missing"
grep -q '^ATTENDEE:' "$WORK_DIR/out.ics" || fail "repeatable attendees missing"

run --keep-prop CONFERENCE
grep -q '^CONFERENCE:' "$WORK_DIR/out.ics" || fail "keep-prop exact failed"

run --keep-prop 'X-APPLE-*'
grep -q '^X-APPLE-STRUCTURED-LOCATION' "$WORK_DIR/out.ics" || fail "keep-prop prefix failed"
grep -q '^X-CUSTOM' "$WORK_DIR/out.ics" && fail "keep-prop prefix kept other X-"

run --drop-prop UID,PRODID,DTSTAMP
grep -q '^UID:' "$WORK_DIR/out.ics" && fail "UID not dropped"
grep -q '^PRODID:' "$WORK_DIR/out.ics" && fail "PRODID not dropped"
grep -q '^DTSTAMP:' "$WORK_DIR/out.ics" && fail "DTSTAMP not dropped"
grep -q '^SUMMARY:Meeting' "$WORK_DIR/out.ics" || fail "SUMMARY dropped unexpectedly"

run --keep description --drop-prop DESCRIPTION
grep -q '^DESCRIPTION:' "$WORK_DIR/out.ics" && fail "drop-prop did not override keep"

"$SCRIPT" --stdout --keep nope "$WORK_DIR/in.ics" > /dev/null 2>&1 && fail "unknown group accepted"

echo "PASS: $(basename "$0")"
