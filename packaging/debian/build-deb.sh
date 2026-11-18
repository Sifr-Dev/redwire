#!/usr/bin/env bash
#
# Build the redwire .deb without debhelper. debhelper is available on Debian
# and Ubuntu, but not on the Arch host where this recipe was verified. The
# steps mirror debian/rules and produce the same staged tree dpkg-buildpackage
# would.
#
# The build always starts from the v0.1.1 tag tarball, whose SHA256 is pinned
# below, never from the working tree.
#
# Usage: packaging/debian/build-deb.sh [output-directory]
#
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
DEBIAN="$ROOT/packaging/debian"
DEB_VERSION=$(dpkg-parsechangelog -l "$DEBIAN/changelog" -S Version)
VERSION=${DEB_VERSION%-*}
TARBALL_SHA256=fa55158381514f363b3271c217371323046a2a66df55ed8fd22ac371625ad83b
OUT=${1:-$ROOT/dist}

for tool in dpkg dpkg-deb dpkg-parsechangelog go curl tar sha256sum make; do
	command -v "$tool" >/dev/null || {
		echo "missing build tool: $tool" >&2
		exit 1
	}
done

WORK=$(mktemp -d "${TMPDIR:-/tmp}/redwire-deb.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

TARBALL="$WORK/redwire-$VERSION.tar.gz"
if [ -n "${REDWIRE_TARBALL:-}" ]; then
	cp "$REDWIRE_TARBALL" "$TARBALL"
else
	curl -fsSL --retry 5 -o "$TARBALL" \
		"https://github.com/Sifr-Dev/redwire/archive/refs/tags/v$VERSION.tar.gz"
fi
printf '%s  %s\n' "$TARBALL_SHA256" "$TARBALL" | sha256sum -c -

tar xzf "$TARBALL" -C "$WORK"
SRC="$WORK/redwire-$VERSION"
cp -a "$DEBIAN" "$SRC/debian"
chmod +x "$SRC/debian/rules"

make -C "$SRC" -f debian/rules override_dh_auto_build
make -C "$SRC" -f debian/rules override_dh_auto_test
make -C "$SRC" -f debian/rules override_dh_auto_install

stage="$SRC/debian/redwire"
docdir="$stage/usr/share/doc/redwire"
mkdir -p "$docdir" "$stage/DEBIAN"
install -m644 "$SRC/debian/copyright" "$docdir/copyright"
gzip -9n -c "$SRC/debian/changelog" >"$docdir/changelog.Debian.gz"
chmod 644 "$docdir"/*

arch=$(dpkg --print-architecture)
installed_size=$(du -sk "$stage" | cut -f1)
{
	printf 'Package: redwire\n'
	printf 'Version: %s\n' "$DEB_VERSION"
	printf 'Architecture: %s\n' "$arch"
	printf 'Maintainer: Mohamed Salahy <264395179+mohamedsalahi@users.noreply.github.com>\n'
	printf 'Installed-Size: %s\n' "$installed_size"
	printf 'Section: database\n'
	printf 'Priority: optional\n'
	printf 'Homepage: https://github.com/Sifr-Dev/redwire\n'
	sed -n '/^Description:/,$p' "$SRC/debian/control"
} >"$stage/DEBIAN/control"
chmod 644 "$stage/DEBIAN/control"
chmod 755 "$stage/DEBIAN"

(cd "$stage" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' |
	sort -z | xargs -0 md5sum >DEBIAN/md5sums)
chmod 644 "$stage/DEBIAN/md5sums"

mkdir -p "$OUT"
artifact="$OUT/redwire_${DEB_VERSION}_${arch}.deb"
dpkg-deb --build --root-owner-group "$stage" "$artifact"
echo "$artifact"
