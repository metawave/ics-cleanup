# ICS Cleaner

Some calendar tools export very bloated ICS files with fields that other tools reject. This script reduces an ICS file to the bare minimum and lets you opt back in to the parts you want to keep.

It is a single Perl script that uses only core modules. Linux and macOS with Perl 5 are supported. Windows is not supported.

## Usage

1. Download `cleanup.sh`.
2. Make it executable: `chmod +x cleanup.sh`.
3. Run it with one ICS file: `./cleanup.sh <mycalendarfile.ics>`.

By default the file is cleaned in place, and a backup named `<file>.YYYYMMDD-HHMMSS.backup` is created first. Exactly one file is accepted. If no file, more than one file, or a missing file is given, the script exits with a non-zero status and changes nothing. Put `--` before a file name that starts with a dash.

```
./cleanup.sh calendar.ics
./cleanup.sh --keep description,location calendar.ics
./cleanup.sh --stdout calendar.ics > cleaned.ics
```

## Kept by default

- `VCALENDAR`: `VERSION`, `PRODID`
- `VEVENT`: `UID`, `DTSTAMP`, `DTSTART`, `DTEND`, `DURATION`, `SUMMARY`, `RRULE`, `RDATE`, `EXDATE`, `RECURRENCE-ID`
- `VTIMEZONE`: only the blocks whose `TZID` is referenced by a kept property, including their `STANDARD` and `DAYLIGHT` subcomponents and the standard fields `DTSTART`, `TZOFFSETFROM`, `TZOFFSETTO`, `TZNAME`, `RRULE`, `RDATE`, and `EXDATE`

Everything else is dropped, including `X-*` properties, `VALARM`, `VTODO`, `VJOURNAL`, and `VFREEBUSY`.

Property names are matched case-insensitively and may have parameters. Kept properties are written unchanged. Folded lines are unfolded before parsing, and lines longer than 75 octets are folded again without splitting UTF-8 characters. The original line endings are preserved.

If a kept property references a `TZID` that has no `VTIMEZONE` block, or if an unreferenced `VTIMEZONE` block is dropped, a notice is printed to stderr.

Malformed input, such as a missing `VCALENDAR` or a mismatched or unclosed `BEGIN`/`END`, is rejected without changing the file or creating a backup.

## Options

| Option | Effect |
| --- | --- |
| `--keep GROUP` | Keep a group. Repeatable and comma-separated. |
| `--keep-prop NAME` | Keep a property by exact name, or by a prefix ending in `*` such as `X-WR-*`. Repeatable and comma-separated. |
| `--drop-prop NAME` | Drop a property even if it would otherwise be kept, for example `--drop-prop UID,PRODID,DTSTAMP` for broken exports. Repeatable and comma-separated. |
| `--stdout` | Write the result to stdout. The input file is not modified and no backup is created. |
| `--no-backup` | Modify the file in place without creating a backup. |
| `-h`, `--help` | Show usage. |

`--drop-prop` wins over the default set and over `--keep` and `--keep-prop`.

### `--keep` groups

| Group | Keeps |
| --- | --- |
| `alarms` | `VALARM` blocks inside kept events and todos, with `ACTION`, `TRIGGER`, `DESCRIPTION`, `SUMMARY`, `REPEAT`, `DURATION`, and `ATTENDEE` |
| `attendees` | `ORGANIZER`, `ATTENDEE` |
| `description` | `DESCRIPTION` |
| `location` | `LOCATION`, `GEO` |
| `url` | `URL` |
| `categories` | `CATEGORIES` |
| `status` | `STATUS` |
| `class` | `CLASS` |
| `transp` | `TRANSP` |
| `priority` | `PRIORITY` |
| `sequence` | `SEQUENCE` |
| `timestamps` | `CREATED`, `LAST-MODIFIED` |
| `method` | `METHOD`, `CALSCALE` on `VCALENDAR` |
| `calname` | `X-WR-CALNAME`, `X-WR-CALDESC` on `VCALENDAR` |
| `todos` | `VTODO` blocks with `UID`, `DTSTAMP`, `DTSTART`, `DUE`, `DURATION`, `SUMMARY`, `COMPLETED`, `PERCENT-COMPLETE`, `RRULE`, `RDATE`, `EXDATE`, `RECURRENCE-ID`, plus any enabled groups |
| `all-timezones` | Every `VTIMEZONE` block, even if unreferenced |
| `x-props` | `X-*` properties in kept components |

## Tests

```
for test in tests/test_*.sh; do bash "$test" || exit 1; done
```
