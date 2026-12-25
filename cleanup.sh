#!/bin/bash
set -euo pipefail

# Must give filename
if [ -z "${1:-}" ]; then
  echo "No argument supplied" >&2
  exit 1
fi

# Only one file is supported; abort instead of silently skipping the others
if [ "$#" -gt 1 ]; then
  echo "Only one file supported, but $# arguments were given" >&2
  exit 1
fi

if [ ! -f "$1" ] || [ ! -r "$1" ]; then
  echo "File not found or not readable: $1" >&2
  exit 1
fi

# Check prequisites
command -v perl >/dev/null 2>&1 || {
  echo "perl not found or not in PATH" >&2
  exit 1
}

# Create backup
cp -- "$1" "$1.$(date "+%Y%m%d-%H%M%S").backup"

# Unfold lines
#
# RFC 5545 folds long lines: a line starting with a space or tab continues the previous one.
# Joining them first lets every rule below match a whole property instead of only its first line.
perl -0777 -pi -e 's/\r?\n[ \t]//g' "$1"

# Remove calendar properties in a single pass. Comment out any rule you want to keep.
perl_rules=$(cat <<'PERL'
# Remove X Tokens
#
# The Format is extensible with X- prefixed values, depending on the app, it's safe to remove those, 
# if you transfer from one software to another, but can be helpful if you export and import it in the same kind of software
  s/^X-[^:\r\n]*(?:;[^:\r\n]*)?:.*$//mig;
# if you only whish to remove microsoft tokens:
#   s/^X-[^:\r\n]*(?:;[^:\r\n]*)?:.*$//mig;

# Remove Product ID
#
# Information in which program you've exported the calendar
# Required by RFC 5545 (VCALENDAR); uncomment only if you need to strip the generating app.
#   s/^PRODID(?:;[^:\r\n]*)?:.*$//mig;

# Remove UID's
#
# Sometimes calendar exports (faulty ones) get same UID's for the same event, so remove UIDs completely
# Required by RFC 5545; uncomment only for broken exports (e.g. duplicate UIDs).
#   s/^UID(?:;[^:\r\n]*)?:.*$//mig;

# Remove SEQUENCE
#
# This flags each component on which revision this item is, example: an organizer edits the time, the sequence is then incremented
# for exports we don't need that component anymore (at least sometimes).
  s/^SEQUENCE(?:;[^:\r\n]*)?:.*$//mig;

# Remove DTSTAMP
#
# Like SEQUENCE this is used to determine which calendar entry overwrites the other in the case of conflicts. In an export/import we might not need this
# Required by RFC 5545; uncomment only for broken exports.
#   s/^DTSTAMP(?:;[^:\r\n]*)?:.*$//mig;

# Remove created
#
# The information when an item was created is not important for importing
  s/^CREATED(?:;[^:\r\n]*)?:.*$//mig;

# Remove TRANSP
#
# Required if free/busy is implemented, don't see the need for that
  s/^TRANSP(?:;[^:\r\n]*)?:.*$//mig;

# Remove Alarms
#
# In case if you want to remove all alarms on all events, you can enable this line (but you don't want to do that normally, but can be useful)
  # s/^BEGIN:VALARM[ \t]*\r?\n.*?^END:VALARM[ \t]*(?:\r?\n|\z)//mgs;

# Remove Conference Links
#
# This might be a extension of Outlook, where one can add conference details to the event
  s/^CONFERENCE(?:;[^:\r\n]*)?:.*$//mig;

# Remove empty lines
  s/^[^\S\n]*\n//mg;
  s/(\n|\A)\K[^\S\n]+\z//s;
PERL
)
perl -0777 -pi -e "$perl_rules" -- "$1"

# Remove Timezone (VTIMEZONE)
#
# This might only be needed if you're in a custom timezone or a calendar should have a specific timezone, sometimes
# this confuses applications if you've already set a timezone on a calendar and want to import it in another way.
# RFC 5545 requires a VTIMEZONE definition for every TZID that is referenced.
# Removing the block while TZID parameters remain would leave them undefined,
# so the block is only removed when no TZID reference is left after the other rules.
# Lines are unfolded for this check only, because a TZID parameter may be split by folding.
if perl -0777 -ne '$unfolded = $_; $unfolded =~ s/\r?\n[ \t]//g; exit((grep { /^[^:\r\n]*;\s*TZID\s*=/i } split /\n/, $unfolded) ? 0 : 1)' "$1"; then
  echo "Keeping VTIMEZONE: the file still references a time zone via TZID" >&2
else
  perl -0777 -pi -e 's/^BEGIN:VTIMEZONE[ \t]*\r?\n.*?^END:VTIMEZONE[ \t]*(?:\r?\n|\z)//mgsi' "$1"
fi

# Fold lines
#
# Refold lines longer than 75 octets (RFC 5545) without splitting multi-byte UTF-8 characters
perl -pi -e '
  my ($content, $line_end) = /^(.*?)(\r?\n)?\z/s;
  my $eol = $line_end // "\r\n";
  my ($folded, $limit) = ("", 75);
  while (length($content) > $limit) {
    my $cut = $limit;
    $cut-- while (ord(substr($content, $cut, 1)) & 0xC0) == 0x80;
    $folded .= substr($content, 0, $cut) . $eol . " ";
    $content = substr($content, $cut);
    $limit = 74;
  }
  $_ = $folded . $content . ($line_end // "");
' "$1"
