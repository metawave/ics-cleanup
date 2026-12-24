#!/bin/bash
set -euo pipefail

# Must give filename
if [ -z "${1:-}" ]; then
  echo "No argument supplied" >&2
  exit 1
fi

# Check prequisites
command -v perl >/dev/null 2>&1 || {
  echo "perl not found or not in PATH" >&2
  exit 1
}

# Create backup
cp -- "$1" "$1.$(date "+%Y%m%d-%H%M%S").backup"

# Remove calendar properties in a single pass. Comment out any rule you want to keep.
perl_rules=$(cat <<'PERL'
# Remove X Tokens
#
# The Format is extensible with X- prefixed values, depending on the app, it's safe to remove those, 
# if you transfer from one software to another, but can be helpful if you export and import it in the same kind of software
  s/^X-.*$//mg;
# if you only whish to remove microsoft tokens:
#   s/^X-.*$//mg;

# Remove Product ID
#
# Information in which program you've exported the calendar
# Required by RFC 5545 (VCALENDAR); uncomment only if you need to strip the generating app.
#   s/^PRODID:.*$//mg;

# Remove Timezone (VTIMEZONE)
#
# This might only be needed if you're in a custom timezone or a calendar should have a specific timezone, sometimes
# this confuses applications if you've already set a timezone on a calendar and want to import it in another way.
  s/^BEGIN:VTIMEZONE[ \t]*\r?\n.*?^END:VTIMEZONE[ \t]*(?:\r?\n|\z)//mgs;

# Remove UID's
#
# Sometimes calendar exports (faulty ones) get same UID's for the same event, so remove UIDs completely
# Required by RFC 5545; uncomment only for broken exports (e.g. duplicate UIDs).
#   s/^UID:.*$//mg;

# Remove SEQUENCE
#
# This flags each component on which revision this item is, example: an organizer edits the time, the sequence is then incremented
# for exports we don't need that component anymore (at least sometimes).
  s/^SEQUENCE:.*$//mg;

# Remove DTSTAMP
#
# Like SEQUENCE this is used to determine which calendar entry overwrites the other in the case of conflicts. In an export/import we might not need this
# Required by RFC 5545; uncomment only for broken exports.
#   s/^DTSTAMP:.*$//mg;

# Remove created
#
# The information when an item was created is not important for importing
  s/^CREATED:.*$//mg;

# Remove TRANSP
#
# Required if free/busy is implemented, don't see the need for that
  s/^TRANSP:.*$//mg;

# Remove Alarms
#
# In case if you want to remove all alarms on all events, you can enable this line (but you don't want to do that normally, but can be useful)
  # s/^BEGIN:VALARM[ \t]*\r?\n.*?^END:VALARM[ \t]*(?:\r?\n|\z)//mgs;

# Remove Conference Links
#
# This might be a extension of Outlook, where one can add conference details to the event
  s/^CONFERENCE;.*$//mg;

# Remove empty lines
  s/^[^\S\n]*\n//mg;
  s/(\n|\A)\K[^\S\n]+\z//s;
PERL
)
perl -0777 -pi -e "$perl_rules" -- "$1"
