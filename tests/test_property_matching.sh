#!/bin/bash
# Verifies that the removal rules match properties case-insensitively and with parameters (issue #8).

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

run_cleanup() {
  cp "$1" "$WORK_DIR/input.ics"
  "$SCRIPT" "$WORK_DIR/input.ics" > /dev/null 2>&1 || fail "cleanup.sh exited with $?"
}

assert_gone() {
  grep -qi -- "$1" "$WORK_DIR/input.ics" && fail "$2: '$1' still present"
  return 0
}

assert_kept() {
  grep -q -- "$1" "$WORK_DIR/input.ics" || fail "$2: '$1' missing"
}

# Lowercase property names
printf 'begin:vcalendar
prodid:-//x//EN
x-wr-calname:Lower
begin:vtimezone
tzid:Europe/Zurich
end:vtimezone
begin:vevent
uid:1
sequence:0
dtstamp:20260101T000000Z
created:20260101T000000Z
transp:OPAQUE
summary:Lowercase
end:vevent
end:vcalendar
' > "$WORK_DIR/lower.ics"
run_cleanup "$WORK_DIR/lower.ics"
for prop in 'x-wr-calname:' 'vtimezone' 'sequence:' 'created:' 'transp:'; do
  assert_gone "$prop" "lowercase"
done
for prop in 'prodid:' 'uid:' 'dtstamp:'; do
  assert_kept "$prop" "lowercase"
done
assert_kept 'summary:Lowercase' "lowercase"
assert_kept 'end:vcalendar' "lowercase"

# Properties with parameters
printf 'BEGIN:VCALENDAR
PRODID;X-P=1:-//x//EN
X-WR-CALNAME;LANGUAGE=en:Params
BEGIN:VEVENT
UID;X-P:1
SEQUENCE;X-P:0
DTSTAMP;TZID=x:20260101T000000Z
CREATED;X-P:20260101T000000Z
TRANSP;X-P:OPAQUE
CONFERENCE;VALUE=URI:https://meet.example/y
SUMMARY:Params
END:VEVENT
END:VCALENDAR
' > "$WORK_DIR/params.ics"
run_cleanup "$WORK_DIR/params.ics"
for prop in 'X-WR-CALNAME;' 'SEQUENCE;' 'CREATED;' 'TRANSP;' 'CONFERENCE;'; do
  assert_gone "$prop" "parameters"
done
for prop in 'PRODID;' 'UID;' 'DTSTAMP;'; do
  assert_kept "$prop" "parameters"
done
assert_kept 'SUMMARY:Params' "parameters"

# CONFERENCE without parameters, mixed case
printf 'BEGIN:VCALENDAR
BEGIN:VEVENT
CONFERENCE:https://meet.example/x
Conference;VALUE=URI:https://meet.example/z
Uid:Mixed
SUMMARY:Conference
END:VEVENT
END:VCALENDAR
' > "$WORK_DIR/conference.ics"
run_cleanup "$WORK_DIR/conference.ics"
assert_gone 'CONFERENCE:https' "conference without parameters"
assert_gone 'Conference;VALUE' "mixed case conference"
assert_kept 'Uid:Mixed' "mixed case uid kept by default"
assert_kept 'SUMMARY:Conference' "conference"

# Similar names must not be removed
printf 'BEGIN:VCALENDAR
BEGIN:VEVENT
UIDX:keep
SEQUENCES:keep
XSUMMARY:keep
SUMMARY:UID:not a property
END:VEVENT
END:VCALENDAR
' > "$WORK_DIR/similar.ics"
run_cleanup "$WORK_DIR/similar.ics"
for prop in 'UIDX:keep' 'SEQUENCES:keep' 'XSUMMARY:keep' 'SUMMARY:UID:not a property'; do
  assert_kept "$prop" "similar names"
done

# Uppercase properties without parameters are still removed (LF line endings)
printf 'BEGIN:VCALENDAR
X-WR-CALNAME:Upper
BEGIN:VTIMEZONE
TZID:Europe/Zurich
END:VTIMEZONE
BEGIN:VEVENT
UID:42
DTSTAMP:20260101T000000Z
SUMMARY:Upper
END:VEVENT
END:VCALENDAR
' > "$WORK_DIR/upper.ics"
run_cleanup "$WORK_DIR/upper.ics"
for prop in 'X-WR-CALNAME' 'VTIMEZONE'; do
  assert_gone "$prop" "uppercase"
done
for prop in 'UID:42' 'DTSTAMP'; do
  assert_kept "$prop" "uppercase"
done
assert_kept 'SUMMARY:Upper' "uppercase"

echo "PASS: $(basename "$0")"
