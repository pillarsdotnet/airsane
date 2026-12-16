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
# NOTHING HERE VERIFIES WHAT IT DOWNLOADS, and that is unchanged. Upstream
# publishes neither a sums file nor a signature, so debian/upstream/checksums
# records what was packaged rather than attesting to it - a weaker guarantee
# than the binary repacks in this estate have, said plainly rather than
# dressed up. A git ref is at least self-describing: the commit id names the
# tree it came from, which a tarball URL does not.
set -eu

ref="${1:-master}"
repo="${AIRSANE_UPSTREAM:-https://github.com/SimulPiscator/AirSane.git}"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT

echo "fetching $repo at $ref" >&2
git clone --quiet "$repo" "$workdir/AirSane"
git -C "$workdir/AirSane" checkout --quiet "$ref"

sha="$(git -C "$workdir/AirSane" rev-parse --short=7 HEAD)"
# The COMMITTER date, not the author date, and in UTC: a rebased or
# cherry-picked commit keeps its author date, so two different trees could
# otherwise claim the same stamp.
stamp="$(TZ=UTC git -C "$workdir/AirSane" show -s \
    --format=%cd --date=format-local:%Y%m%d%H%M%S HEAD)"
# The last release tag that is an ancestor, so the version stays ordered
# against upstream's own numbering rather than guessing the next one.
base="$(git -C "$workdir/AirSane" describe --tags --abbrev=0 --match 'v[0-9]*' \
    HEAD 2>/dev/null | sed 's/^v//')"
base="${base:-0}"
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
printf 'upstream-commit: %s\n' \
    "$(cd "$workdir" 2>/dev/null; echo "$sha")" >> debian/upstream/checksums
cat debian/upstream/checksums

echo "wrote ../airsane_${version}.orig.tar.gz" >&2
echo >&2
echo "Next: dch --newversion ${version}-1 and commit the vendored tree." >&2
