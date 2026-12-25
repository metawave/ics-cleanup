# ICS Cleaner

When you export calendars from Outlook, macOS Calendar, callendars get polluted with unnecessary information, which will later prevent you from importing it successfully into other kind of calendar apps.

This script should help to remove unnecessary information, but be aware, that not every rule I've used will be suited for your needs, so double-check each rule and remove/comment those which you won't use! I'll try and help you by commenting every step/rule when it should be applied, and what it means and does.


## Usage
invoke this script like this:
1. Download `cleanup.sh`
1. Make it executable `chmod +x cleanup.sh`
1. Execute with your ICS file as parameter `./cleanup.sh <mycalendarfile.ics>`. Only one file can be passed at a time; if more than one argument is given, the script prints an error and exits with a non-zero status without changing any file.

The script will create a backup first, before applying any changes! look for a `.backup` file if you need to go back.

## Required properties

By default, the script keeps `PRODID`, `UID`, and `DTSTAMP`, because RFC 5545 requires them. Removing them produces invalid iCalendar files that strict calendar apps may reject, and without `UID` events can be duplicated on re-import. This is a change from earlier versions, which removed these properties by default.

If you need to work around a faulty export (for example duplicate `UID`s), uncomment the corresponding rules in `cleanup.sh`.

Folded lines (RFC 5545) are unfolded before the rules are applied, so a removed property never leaves continuation lines behind. At the end, lines longer than 75 octets are folded again.

## Time zones (VTIMEZONE)

The `VTIMEZONE` block is only removed if the cleaned file no longer references a time zone. If any property still has a `TZID` parameter (for example `DTSTART;TZID=Europe/Zurich:...`), the block is kept and a notice is printed to stderr, because RFC 5545 requires a `VTIMEZONE` definition for every referenced `TZID`.
