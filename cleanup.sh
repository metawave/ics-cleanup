#!/usr/bin/env perl
use strict;
use warnings;

use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Temp qw(tempfile);
use Getopt::Long qw(GetOptions);
use POSIX qw(strftime);

my %GROUP_PROPERTIES = (
  attendees   => [qw(ORGANIZER ATTENDEE)],
  description => [qw(DESCRIPTION)],
  location    => [qw(LOCATION GEO)],
  url         => [qw(URL)],
  categories  => [qw(CATEGORIES)],
  status      => [qw(STATUS)],
  class       => [qw(CLASS)],
  transp      => [qw(TRANSP)],
  priority    => [qw(PRIORITY)],
  sequence    => [qw(SEQUENCE)],
  timestamps  => [qw(CREATED LAST-MODIFIED)],
);
my @COMPONENT_GROUPS = qw(alarms method calname todos all-timezones x-props);
my %KNOWN_GROUPS = map { $_ => 1 } (keys %GROUP_PROPERTIES, @COMPONENT_GROUPS);

my %DEFAULT_PROPERTIES = (
  VCALENDAR => [qw(VERSION PRODID)],
  VEVENT    => [qw(UID DTSTAMP DTSTART DTEND DURATION SUMMARY RRULE RDATE EXDATE RECURRENCE-ID)],
  VTODO     => [qw(UID DTSTAMP DTSTART DUE DURATION SUMMARY COMPLETED PERCENT-COMPLETE RRULE RDATE EXDATE RECURRENCE-ID)],
  VALARM    => [qw(ACTION TRIGGER DESCRIPTION SUMMARY REPEAT DURATION ATTENDEE)],
  VTIMEZONE => [qw(TZID)],
  STANDARD  => [qw(DTSTART TZOFFSETFROM TZOFFSETTO TZNAME RRULE RDATE EXDATE)],
);
$DEFAULT_PROPERTIES{DAYLIGHT} = $DEFAULT_PROPERTIES{STANDARD};

sub fail {
  my ($message) = @_;
  print STDERR "cleanup.sh: $message\n";
  exit 1;
}

sub usage {
  return <<'USAGE';
Usage: cleanup.sh [options] FILE

Reduces an ICS file to the bare minimum by keeping only allowlisted
components and properties. Modifies FILE in place after creating a
timestamped backup (FILE.YYYYMMDD-HHMMSS.backup).

Kept by default:
  VCALENDAR   VERSION, PRODID
  VEVENT      UID, DTSTAMP, DTSTART, DTEND, DURATION, SUMMARY,
              RRULE, RDATE, EXDATE, RECURRENCE-ID
  VTIMEZONE   only blocks referenced by a kept property via TZID,
              with STANDARD/DAYLIGHT and their standard fields

Options:
  --keep GROUP      keep a group (repeatable, comma-separated):
                      alarms         VALARM blocks
                      attendees      ORGANIZER, ATTENDEE
                      description    DESCRIPTION
                      location       LOCATION, GEO
                      url            URL
                      categories     CATEGORIES
                      status         STATUS
                      class          CLASS
                      transp         TRANSP
                      priority       PRIORITY
                      sequence       SEQUENCE
                      timestamps     CREATED, LAST-MODIFIED
                      method         METHOD, CALSCALE
                      calname        X-WR-CALNAME, X-WR-CALDESC
                      todos          VTODO blocks
                      all-timezones  all VTIMEZONE blocks
                      x-props        X-* properties
  --keep-prop NAME  keep a property by name, or by prefix ending in *
                    (repeatable, comma-separated)
  --drop-prop NAME  drop a property even if kept otherwise
                    (repeatable, comma-separated)
  --stdout          write to stdout; do not modify FILE or create a backup
  --no-backup       modify FILE in place without a backup
  -h, --help        show this help

Use -- before a FILE whose name starts with a dash.
Supported on Linux and macOS with Perl 5. Windows is not supported.
USAGE
}

sub split_list {
  my (@values) = @_;
  return map { my $item = $_; $item =~ s/^\s+|\s+\z//g; $item } map { split /,/ } @values;
}

sub parse_options {
  my (%options, @keep, @keep_properties, @drop_properties, $help);
  Getopt::Long::Configure(qw(no_auto_abbrev no_ignore_case permute));
  GetOptions(
    "keep=s"      => \@keep,
    "keep-prop=s" => \@keep_properties,
    "drop-prop=s" => \@drop_properties,
    "stdout"      => \$options{stdout},
    "no-backup"   => \$options{no_backup},
    "help|h"      => \$help,
  ) or fail("invalid options (see --help)");

  if ($help) {
    print usage();
    exit 0;
  }

  for my $group (split_list(@keep)) {
    fail("unknown --keep group: $group (see --help)") unless $KNOWN_GROUPS{lc $group};
    $options{groups}{lc $group} = 1;
  }
  for my $name (split_list(@keep_properties)) {
    fail("empty --keep-prop name") if $name eq "";
    push @{$options{keep_properties}}, uc $name;
  }
  for my $name (split_list(@drop_properties)) {
    fail("empty --drop-prop name") if $name eq "";
    push @{$options{drop_properties}}, uc $name;
  }

  fail("no input file given (see --help)") if @ARGV == 0;
  fail("only one file supported, but " . scalar(@ARGV) . " arguments were given") if @ARGV > 1;
  $options{file} = $ARGV[0];
  fail("file not found or not readable: $options{file}") unless -f $options{file} && -r $options{file};
  return \%options;
}

sub matches_name {
  my ($name, $patterns) = @_;
  for my $pattern (@{$patterns || []}) {
    return 1 if $pattern eq $name;
    if ($pattern =~ /\*\z/) {
      my $prefix = substr($pattern, 0, -1);
      return 1 if index($name, $prefix) == 0;
    }
  }
  return 0;
}

# Splits an unfolded content line into uppercased property name, parameter
# text, and the original line. Returns nothing if the line is not a property.
sub parse_property {
  my ($line) = @_;
  my $quoted = 0;
  for my $index (0 .. length($line) - 1) {
    my $char = substr($line, $index, 1);
    $quoted = !$quoted if $char eq '"';
    next if $quoted || $char ne ":";
    my $head = substr($line, 0, $index);
    my ($name, $parameters) = $head =~ /\A([^;]*)(?:;(.*))?\z/s;
    return (uc $name, $parameters // "", $line);
  }
  return;
}

sub tzid_references {
  my ($parameters) = @_;
  my @references;
  for my $parameter (split /;(?=(?:[^"]*"[^"]*")*[^"]*\z)/, $parameters) {
    my ($name, $value) = split /=/, $parameter, 2;
    next unless defined $value && uc($name) eq "TZID";
    $value =~ s/\A"(.*)"\z/$1/s;
    push @references, uc $value;
  }
  return @references;
}

sub parse_calendar {
  my ($text) = @_;
  my @stack;
  my $root;
  my $line_number = 0;
  for my $line (split /\r?\n/, $text) {
    $line_number++;
    next if $line =~ /\A[ \t]*\z/;
    my ($name, undef, undef) = parse_property($line);
    fail("line $line_number is not a valid content line: $line") unless defined $name && $name ne "";

    if ($name eq "BEGIN") {
      my $component = uc substr($line, index($line, ":") + 1);
      $component =~ s/[ \t]+\z//;
      fail("line $line_number has an empty BEGIN") if $component eq "";
      my $node = { name => $component, begin => $line, items => [] };
      if (@stack) {
        push @{$stack[-1]{items}}, $node;
      } elsif ($root) {
        fail("more than one top-level component");
      } else {
        $root = $node;
      }
      push @stack, $node;
      next;
    }

    if ($name eq "END") {
      my $component = uc substr($line, index($line, ":") + 1);
      $component =~ s/[ \t]+\z//;
      fail("line $line_number: END:$component without matching BEGIN") unless @stack;
      my $node = pop @stack;
      fail("line $line_number: END:$component does not match BEGIN:$node->{name}") unless $node->{name} eq $component;
      $node->{end} = $line;
      next;
    }

    fail("line $line_number is outside of VCALENDAR") unless @stack;
    push @{$stack[-1]{items}}, { property => $line, name => $name, parameters => (parse_property($line))[1] };
  }
  fail("unclosed BEGIN:$stack[-1]{name}") if @stack;
  fail("missing BEGIN:VCALENDAR") unless $root && $root->{name} eq "VCALENDAR";
  return $root;
}

sub build_allowlist {
  my ($options) = @_;
  my %allowed;
  for my $component (keys %DEFAULT_PROPERTIES) {
    $allowed{$component} = { map { $_ => 1 } @{$DEFAULT_PROPERTIES{$component}} };
  }
  for my $group (keys %GROUP_PROPERTIES) {
    next unless $options->{groups}{$group};
    for my $component (qw(VEVENT VTODO)) {
      $allowed{$component}{$_} = 1 for @{$GROUP_PROPERTIES{$group}};
    }
  }
  if ($options->{groups}{method}) {
    $allowed{VCALENDAR}{$_} = 1 for qw(METHOD CALSCALE);
  }
  if ($options->{groups}{calname}) {
    $allowed{VCALENDAR}{$_} = 1 for qw(X-WR-CALNAME X-WR-CALDESC);
  }
  return \%allowed;
}

sub property_kept {
  my ($options, $allowed, $component, $name) = @_;
  return 0 if matches_name($name, $options->{drop_properties});
  return 1 if matches_name($name, $options->{keep_properties});
  return 1 if $options->{groups}{"x-props"} && $name =~ /\AX-/;
  return $allowed->{$component}{$name} ? 1 : 0;
}

sub filter_items {
  my ($options, $allowed, $component, $items, $referenced) = @_;
  my @kept;
  for my $item (@$items) {
    if ($item->{property}) {
      next unless property_kept($options, $allowed, $component, $item->{name});
      push @kept, $item;
      push @$referenced, tzid_references($item->{parameters});
      next;
    }
    if ($item->{name} eq "VALARM" && $options->{groups}{alarms} && ($component eq "VEVENT" || $component eq "VTODO")) {
      push @kept, filter_component($options, $allowed, $item, $referenced);
      next;
    }
    if ($component eq "VTIMEZONE" && ($item->{name} eq "STANDARD" || $item->{name} eq "DAYLIGHT")) {
      push @kept, filter_component($options, $allowed, $item, $referenced);
    }
  }
  return \@kept;
}

sub filter_component {
  my ($options, $allowed, $node, $referenced) = @_;
  return { %$node, items => filter_items($options, $allowed, $node->{name}, $node->{items}, $referenced) };
}

sub timezone_id {
  my ($node) = @_;
  for my $item (@{$node->{items}}) {
    next unless $item->{property} && $item->{name} eq "TZID";
    my $quoted = 0;
    for my $index (0 .. length($item->{property}) - 1) {
      my $char = substr($item->{property}, $index, 1);
      $quoted = !$quoted if $char eq '"';
      next if $quoted || $char ne ":";
      my $value = substr($item->{property}, $index + 1);
      $value =~ s/[ \t]+\z//;
      $value =~ s/\A"(.*)"\z/$1/s;
      return $value;
    }
  }
  return;
}

sub clean_calendar {
  my ($options, $calendar) = @_;
  my $allowed = build_allowlist($options);
  my @referenced;
  my @kept;

  for my $item (@{$calendar->{items}}) {
    if ($item->{property}) {
      next unless property_kept($options, $allowed, "VCALENDAR", $item->{name});
      push @kept, $item;
      push @referenced, tzid_references($item->{parameters});
      next;
    }
    if ($item->{name} eq "VTIMEZONE") {
      push @kept, $item;
      next;
    }
    if ($item->{name} eq "VEVENT" || ($item->{name} eq "VTODO" && $options->{groups}{todos})) {
      push @kept, filter_component($options, $allowed, $item, \@referenced);
    }
  }

  my %referenced = map { $_ => 1 } @referenced;
  my %defined;
  my @dropped;
  my @result;
  for my $item (@kept) {
    if ($item->{name} && $item->{name} eq "VTIMEZONE") {
      my $tzid = timezone_id($item);
      $defined{uc $tzid} = 1 if defined $tzid;
      if ($options->{groups}{"all-timezones"} || (defined $tzid && $referenced{uc $tzid})) {
        push @result, filter_component($options, $allowed, $item, []);
      } else {
        push @dropped, $tzid // "(no TZID)";
      }
      next;
    }
    push @result, $item;
  }

  my %warned;
  for my $tzid (@referenced) {
    next if $defined{$tzid} || $warned{$tzid}++;
    print STDERR "cleanup.sh: warning: referenced time zone $tzid has no VTIMEZONE definition\n";
  }
  print STDERR "cleanup.sh: warning: dropped unreferenced VTIMEZONE: $_\n" for @dropped;

  return { %$calendar, items => \@result };
}

sub render {
  my ($node, $lines) = @_;
  push @$lines, $node->{begin};
  for my $item (@{$node->{items}}) {
    if ($item->{property}) {
      push @$lines, $item->{property};
    } else {
      render($item, $lines);
    }
  }
  push @$lines, $node->{end};
}

sub fold_line {
  my ($line, $eol) = @_;
  my $folded = "";
  my $limit = 75;
  while (length($line) > $limit) {
    my $cut = $limit;
    $cut-- while $cut > 0 && (ord(substr($line, $cut, 1)) & 0xC0) == 0x80;
    $cut = $limit if $cut == 0;
    $folded .= substr($line, 0, $cut) . $eol . " ";
    $line = substr($line, $cut);
    $limit = 74;
  }
  return $folded . $line;
}

sub replace_file {
  my ($file, $content, $backup) = @_;
  my $mode = (stat $file)[2] & 07777;
  my ($handle, $temp_path) = tempfile(".cleanup-XXXXXX", DIR => dirname($file), UNLINK => 0);
  binmode $handle;
  my $written = print {$handle} $content;
  $written &&= close $handle;
  unless ($written) {
    unlink $temp_path;
    fail("could not write temporary file for $file: $!");
  }
  chmod $mode, $temp_path;

  if ($backup) {
    my $backup_path = $file . "." . strftime("%Y%m%d-%H%M%S", localtime) . ".backup";
    unless (copy($file, $backup_path)) {
      unlink $temp_path;
      fail("could not create backup $backup_path: $!");
    }
  }
  unless (rename $temp_path, $file) {
    unlink $temp_path;
    fail("could not replace $file: $!");
  }
}

my $options = parse_options();
my $file = $options->{file};

open my $input, "<:raw", $file or fail("cannot read $file: $!");
my $text = do { local $/; <$input> };
close $input;
$text = "" unless defined $text;

my $eol = $text =~ /\r\n/ ? "\r\n" : "\n";
$text =~ s/\r?\n[ \t]//g;

my $calendar = clean_calendar($options, parse_calendar($text));
my @lines;
render($calendar, \@lines);
my $output = join "", map { fold_line($_, $eol) . $eol } @lines;

if ($options->{stdout}) {
  binmode STDOUT;
  print $output;
} else {
  replace_file($file, $output, !$options->{no_backup});
}
