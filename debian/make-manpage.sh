#!/bin/sh
# Generate a manual page for airsaned from the binary's own option table.
#
# help2man is NOT used, and the reason is specific: "airsaned --help" prints
# its options to stdout and then exits 255. help2man treats a non-zero exit as
# a failure to obtain help text and gives up, so the page has to be assembled
# here. Generating it from the shipped binary still means it cannot drift from
# the installed version, which is the property that matters.
set -eu
binary="${1:?usage: make-manpage.sh BINARY VERSION OUTPUT}"
version="${2:?}"
output="${3:?}"

help=$("$binary" --help 2>&1 || true)
[ -n "$help" ] || { echo "no --help output from $binary" >&2; exit 1; }

{
    printf '.TH AIRSANED 8 "%s" "airsane %s" "System Administration"\n' \
        "$(date -u -d "@${SOURCE_DATE_EPOCH:-$(date -u +%s)}" +%Y-%m-%d)" "$version"
    cat <<'HEAD'
.SH NAME
airsaned \- eSCL/AirScan server for SANE scanners
.SH SYNOPSIS
.B airsaned
.RI [ options ]
.SH DESCRIPTION
.B airsaned
publishes the scanners SANE can see as eSCL (AirScan) devices on the network,
announces them over mDNS, and serves a small web interface for test scans.
It exists for clients that speak eSCL but not SANE.
.PP
There is
.B no authentication
of any kind. Access is decided by client address in
.IR /etc/airsane/access.conf ,
which is the only control over who may scan or reach the web interface.
.PP
.B airsaned
cannot bind a single address. The
.B \-\-interface
option names an interface, so on a host whose interface carries several
addresses the service answers on all of them.
.SH OPTIONS
Defaults shown are the binary's own. On a Debian system these are set from
.IR /etc/default/airsane ,
read by the systemd unit.
HEAD
    # The option table, one .TP per "--option=default<TAB>description" line.
    printf '%s\n' "$help" | sed -n 's/^ *--/--/p' | while IFS= read -r line; do
        opt=$(printf '%s' "$line" | cut -f1)
        desc=$(printf '%s' "$line" | cut -f2-)
        [ -n "$desc" ] || desc="see upstream documentation"
        printf '.TP\n.B %s\n%s\n' "$opt" "$desc"
    done
    cat <<'TAIL'
.SH FILES
.TP
.I /etc/default/airsane
Options for the systemd unit.
.TP
.I /etc/airsane/access.conf
Which client addresses may use the server. Ships permitting every address
local to any interface. An empty file permits every address anywhere.
.TP
.I /etc/airsane/ignore.conf
Regular expressions matched against each device's SANE name; matches are not
published. Its original purpose is avoiding loops with backends that
autodetect eSCL devices.
.TP
.I /etc/airsane/options.conf
Per-device SANE option overrides.
.SH NOTES
Concurrent scans are refused rather than queued. Two clients can each create a
job, but the second to open the device is expected to be told it is busy and
its job is aborted; over HTTP that client receives 503.
.SH SEE ALSO
.BR scanimage (1),
.BR saned (8),
.BR sane\-airscan (5)
.PP
/usr/share/doc/airsane/README.Debian
TAIL
} > "$output"
