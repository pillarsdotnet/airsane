#!/bin/sh
# Fetch an upstream release tarball and record its checksum.
#
# Upstream publishes neither a sums file nor a signature beside its tags, so
# there is nothing to verify a download AGAINST on first fetch. This script
# therefore records what it got rather than checking it, and
# debian/upstream/checksums is a record of what was packaged - not an
# upstream attestation. That is a weaker guarantee than the binary repacks in
# this estate have, and the difference is deliberate: say so rather than imply
# a verification that upstream does not make possible.
set -eu
version="${1:?usage: debian/orig-source.sh VERSION}"
target="airsane-${version}.tar.gz"
url="https://codeload.github.com/SimulPiscator/AirSane/tar.gz/refs/tags/v${version}"
curl -fsSL -o "$target" "$url"
sha256sum "$target" | tee "debian/upstream/checksums"
tar -xzf "$target"
tar --sort=name --owner=root:0 --group=root:0 \
    --mtime="@$(date -u +%s)" \
    -czf "../airsane_${version}.orig.tar.gz" \
    --transform="s,^AirSane-${version},airsane-${version}," \
    "AirSane-${version}"
echo "wrote ../airsane_${version}.orig.tar.gz"
