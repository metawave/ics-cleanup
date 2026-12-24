#!/bin/bash
# Verifies that cleanup.sh aborts when more than one file is passed (issue #9, variant B).

SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/cleanup.sh"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

fail() {
  echo "FAIL: $1" >&2
  exit 1
}

write_calendar() {
  printf 'BEGIN:VCALENDAR
X-WR-CALNAME:Test
BEGIN:VEVENT
UID:42
SUMMARY:%s
END:VEVENT
END:VCALENDAR
' "$2" > "$1"
}

FIRST="$WORK_DIR/first.ics"
SECOND="$WORK_DIR/second calendar.ics"
write_calendar "$FIRST" One
write_calendar "$SECOND" Two
cp "$FIRST" "$WORK_DIR/first.orig"
cp "$SECOND" "$WORK_DIR/second.orig"

STDERR="$("$SCRIPT" "$FIRST" "$SECOND" 2>&1 >/dev/null)"
STATUS=$?
[ "$STATUS" -ne 0 ] || fail "two arguments were accepted (exit code 0)"
echo "$STDERR" | grep -q "Only one file supported" || fail "missing error message, got: $STDERR"
cmp -s "$FIRST" "$WORK_DIR/first.orig" || fail "first file was modified"
cmp -s "$SECOND" "$WORK_DIR/second.orig" || fail "second file was modified"
ls "$WORK_DIR"/*.backup > /dev/null 2>&1 && fail "backup created although the run was aborted"

STDERR="$("$SCRIPT" "$FIRST" "$SECOND" "$FIRST" 2>&1 >/dev/null)"
[ $? -ne 0 ] || fail "three arguments were accepted"
cmp -s "$FIRST" "$WORK_DIR/first.orig" || fail "file was modified with three arguments"

"$SCRIPT" > /dev/null 2>&1
[ $? -ne 0 ] || fail "missing argument was accepted"

"$SCRIPT" "$FIRST" > /dev/null 2>&1 || fail "single argument failed"
grep -q '^UID:' "$FIRST" || fail "UID removed by default for a single argument"
ls "$WORK_DIR"/first.ics.*.backup > /dev/null 2>&1 || fail "no backup created for a single argument"

"$SCRIPT" "$SECOND" > /dev/null 2>&1 || fail "single file name with spaces failed"
grep -q '^UID:' "$SECOND" || fail "UID removed by default for file name with spaces"

echo "PASS: $(basename "$0")"
