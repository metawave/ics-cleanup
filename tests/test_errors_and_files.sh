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

# Malformed input, argument errors, filenames, backup behavior.
write_ok() {
  printf 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nX-WR-CALNAME:Test\r\nBEGIN:VEVENT\r\nUID:42\r\nSUMMARY:Meeting\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n' > "$1"
}

write_ok "$WORK_DIR/Mein Kalender.ics"
"$SCRIPT" "$WORK_DIR/Mein Kalender.ics" || fail "spaces exit $?"
ls "$WORK_DIR"/Mein\ Kalender.ics.*.backup > /dev/null 2>&1 || fail "no backup for spaced name"
grep -q 'X-WR-CALNAME' "$WORK_DIR/Mein Kalender.ics" && fail "X- not removed"
grep -q '^UID:42' "$WORK_DIR/Mein Kalender.ics" || fail "UID missing"

write_ok "$WORK_DIR/stdout.ics"
cp "$WORK_DIR/stdout.ics" "$WORK_DIR/stdout.orig"
"$SCRIPT" --stdout "$WORK_DIR/stdout.ics" > "$WORK_DIR/stdout.out" || fail "stdout exit $?"
cmp -s "$WORK_DIR/stdout.ics" "$WORK_DIR/stdout.orig" || fail "--stdout modified the file"
ls "$WORK_DIR"/stdout.ics.*.backup > /dev/null 2>&1 && fail "--stdout created a backup"
grep -q '^SUMMARY:Meeting' "$WORK_DIR/stdout.out" || fail "stdout output missing summary"

write_ok "$WORK_DIR/nobackup.ics"
"$SCRIPT" --no-backup "$WORK_DIR/nobackup.ics" || fail "no-backup exit $?"
ls "$WORK_DIR"/nobackup.ics.*.backup > /dev/null 2>&1 && fail "--no-backup created a backup"
grep -q 'X-WR-CALNAME' "$WORK_DIR/nobackup.ics" && fail "--no-backup did not clean"

write_ok "$WORK_DIR/-dash.ics"
(cd "$WORK_DIR" && "$SCRIPT" -- -dash.ics) || fail "leading dash exit $?"
grep -q 'X-WR-CALNAME' "$WORK_DIR/-dash.ics" && fail "leading dash file not cleaned"

"$SCRIPT" > /dev/null 2>&1 && fail "0 args accepted"
write_ok "$WORK_DIR/one.ics"
write_ok "$WORK_DIR/two.ics"
cp "$WORK_DIR/one.ics" "$WORK_DIR/one.orig"
"$SCRIPT" "$WORK_DIR/one.ics" "$WORK_DIR/two.ics" > /dev/null 2>&1 && fail ">1 args accepted"
cmp -s "$WORK_DIR/one.ics" "$WORK_DIR/one.orig" || fail ">1 args modified a file"
"$SCRIPT" "$WORK_DIR/missing.ics" > /dev/null 2>&1 && fail "missing file accepted"

printf 'BEGIN:VEVENT\nSUMMARY:No calendar\nEND:VEVENT\n' > "$WORK_DIR/nocal.ics"
cp "$WORK_DIR/nocal.ics" "$WORK_DIR/nocal.orig"
"$SCRIPT" "$WORK_DIR/nocal.ics" > /dev/null 2>&1 && fail "missing VCALENDAR accepted"
cmp -s "$WORK_DIR/nocal.ics" "$WORK_DIR/nocal.orig" || fail "malformed file modified"
ls "$WORK_DIR"/nocal.ics.*.backup > /dev/null 2>&1 && fail "backup created for malformed file"

printf 'BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:Open\nEND:VCALENDAR\n' > "$WORK_DIR/mismatch.ics"
cp "$WORK_DIR/mismatch.ics" "$WORK_DIR/mismatch.orig"
"$SCRIPT" "$WORK_DIR/mismatch.ics" > /dev/null 2>&1 && fail "mismatched END accepted"
cmp -s "$WORK_DIR/mismatch.ics" "$WORK_DIR/mismatch.orig" || fail "mismatched file modified"

printf 'BEGIN:VCALENDAR\nBEGIN:VEVENT\nSUMMARY:Open\n' > "$WORK_DIR/unclosed.ics"
"$SCRIPT" "$WORK_DIR/unclosed.ics" > /dev/null 2>&1 && fail "unclosed component accepted"

write_ok "$WORK_DIR/unknown.ics"
cp "$WORK_DIR/unknown.ics" "$WORK_DIR/unknown.orig"
"$SCRIPT" --keep nope "$WORK_DIR/unknown.ics" > /dev/null 2>&1 && fail "unknown keep group accepted"
cmp -s "$WORK_DIR/unknown.ics" "$WORK_DIR/unknown.orig" || fail "unknown group modified file"

perl -wc "$SCRIPT" > /dev/null || fail "perl -wc failed"
"$SCRIPT" --help > /dev/null || fail "--help failed"

echo "PASS: $(basename "$0")"
