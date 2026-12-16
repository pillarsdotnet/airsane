#!/bin/sh
# Fetch upstream source at a git ref and record what was fetched.
#
# A GIT REF RATHER THAN A RELEASE TAG, SINCE 2026-12-16. This tree used to be
# pinned to upstream's 0.4.16 tag and carried its one change as a quilt patch
# in debian/patches. That made the built package a Debian construction rather
# than the thing proposed upstream, which is exactly the wrong shape for
# testing a pull request: a patch that applies cleanly to a release tarball
# says nothing about whether the same change works on current master, and
# master had already moved the code the patch touched into a new scope block.
# So the tree now carries upstream master with the proposed change applied on
# top, and what is built is what was submitted.
#
# THE VERSION MUST FOLD IN THE GIT STAMP now that this is a moving branch.
# .forgejo/registry-upload explains the scheme and why it used to do the
# opposite: with the tree pinned to a tag, "0.4.16+git..." would have claimed a
# snapshot newer than 0.4.16 and been a lie. It is no longer pinned, the
# snapshot IS newer than 0.4.16, and the upstream version has to say so or an
# 0.4.17 release will not outrank it.
#
# NOTHING HERE VERIFIES UPSTREAM'S OWN IDENTITY, and that is unchanged.
# Upstream publishes neither a sums file nor a signature, so
# debian/upstream/checksums records what was packaged rather than attesting to
# it - a weaker guarantee than the binary repacks in this estate have, said
# plainly rather than dressed up.
#
# THE PIN IS WHAT CARRIES THE WEIGHT. This script used to default to the
# "master" BRANCH, so two runs a week apart produced different source and the
# only record of which was a 7-character abbreviation. It now reads a full
# 40-character SHA from .forgejo/upstream.conf, refuses anything shorter, and
# asserts that HEAD is that commit after checkout. A git commit id covers its
# whole tree and history, so a repository cannot quietly serve different
# content under it.
set -eu

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=/dev/null
. "$repo_root/.forgejo/upstream.conf"

: "${UPSTREAM_REPO:?missing from .forgejo/upstream.conf}"
: "${UPSTREAM_COMMIT:?missing from .forgejo/upstream.conf}"

# An abbreviation would be ambiguous and a branch name would not be pinned.
case "$UPSTREAM_COMMIT" in
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
    *) echo "UPSTREAM_COMMIT must be a full 40-character SHA, got: $UPSTREAM_COMMIT" >&2
       exit 1 ;;
esac

repo="$UPSTREAM_REPO"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

echo "fetching $repo at $UPSTREAM_COMMIT" >&2
git clone --quiet "$repo" "$workdir/AirSane"
git -C "$workdir/AirSane" checkout --quiet "$UPSTREAM_COMMIT"

# THE CHECK THAT MAKES THE PIN MEAN SOMETHING.
got="$(git -C "$workdir/AirSane" rev-parse HEAD)"
if [ "$got" != "$UPSTREAM_COMMIT" ]; then
    echo "FATAL: asked for $UPSTREAM_COMMIT but got $got" >&2
    exit 1
fi
echo "  verified HEAD is $got" >&2

sha="$(git -C "$workdir/AirSane" rev-parse --short=7 HEAD)"
# The COMMITTER date, not the author date, and in UTC: a rebased or
# cherry-picked commit keeps its author date, so two different trees could
# otherwise claim the same stamp.
stamp="$(TZ=UTC git -C "$workdir/AirSane" show -s \
    --format=%cd --date=format-local:%Y%m%d%H%M%S HEAD)"
# The release tag the snapshot descends from. Taken from upstream.conf rather
# than from "git describe", because a fork may not carry upstream's tags and a
# silent fallback to 0 would renumber the package downwards.
base="${UPSTREAM_BASE:?missing from .forgejo/upstream.conf}"
version="${base}+git${stamp}.${sha}"

echo "upstream version: $version" >&2

rm -rf "$workdir/AirSane/.git"
# Reproducible: a fixed mtime from the commit rather than "now", so the same
# ref always produces the same tarball and the checksum below means something.
tar --sort=name --owner=root:0 --group=root:0 \
    --mtime="@$(TZ=UTC date -u -d "$(echo "$stamp" | sed -E \
        's/(....)(..)(..)(..)(..)(..)/\1-\2-\3 \4:\5:\6/')" +%s)" \
    -czf "../airsane_${version}.orig.tar.gz" \
    -C "$workdir" --transform="s,^AirSane,airsane-${version}," \
    AirSane

printf '%s  %s\n' \
    "$(sha256sum "../airsane_${version}.orig.tar.gz" | cut -d' ' -f1)" \
    "airsane_${version}.orig.tar.gz" > debian/upstream/checksums
printf 'upstream-repo: %s\n' "$UPSTREAM_REPO" >> debian/upstream/checksums
printf 'upstream-commit: %s\n' "$UPSTREAM_COMMIT" >> debian/upstream/checksums
cat debian/upstream/checksums

echo "wrote ../airsane_${version}.orig.tar.gz" >&2
echo >&2
echo "Next: dch --newversion ${version}-1 and commit the vendored tree." >&2
