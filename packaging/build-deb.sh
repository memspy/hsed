#!/bin/sh
set -eu

PKG=hsed
ARCH="${1:-}"

case "$ARCH" in
    amd64|arm64) ;;
    *)
        echo "usage: $0 [amd64|arm64]" >&2
        exit 2
        ;;
esac

HERE="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
ROOT="$(CDPATH= cd -- "$HERE/.." && pwd)"
STATIC="$HERE/pkg-static"
CONTROL="$STATIC/DEBIAN/control"

if [ ! -f "$CONTROL" ]; then
    echo "error: package control file not found: $CONTROL" >&2
    exit 1
fi

for required in \
    "$STATIC/DEBIAN/postinst" \
    "$STATIC/DEBIAN/postrm" \
    "$ROOT/backend/systemd/hsed.service" \
    "$ROOT/README.md"
do
    if [ ! -f "$required" ]; then
        echo "error: required packaging input not found: $required" >&2
        exit 1
    fi
done

VERSION="$(awk '$1 == "Version:" { print $2; exit }' "$CONTROL")"
if [ -z "$VERSION" ]; then
    echo "error: could not read Version from $CONTROL" >&2
    exit 1
fi

if ! command -v dpkg-deb >/dev/null 2>&1; then
    echo "error: dpkg-deb is required (install dpkg-dev)" >&2
    exit 1
fi

GO="${GO:-go}"
DIST_DIR="${DIST_DIR:-$ROOT/dist}"
PKGROOT="$HERE/${PKG}_${VERSION}_${ARCH}"
DEB="$HERE/${PKG}_${VERSION}_${ARCH}.deb"

# Reuse the exact same architecture/compiler selection and build rules as
# the regular developer build. BACKEND_CC is passed only when explicitly set.
if [ -n "${BACKEND_CC:-}" ]; then
    make -C "$ROOT" build \
        ARCH="$ARCH" GO="$GO" BACKEND_CC="$BACKEND_CC" DIST_DIR="$DIST_DIR"
else
    make -C "$ROOT" build ARCH="$ARCH" GO="$GO" DIST_DIR="$DIST_DIR"
fi

BIN_DIR="$DIST_DIR/$ARCH"
if [ ! -x "$BIN_DIR/hsedd" ] || [ ! -x "$BIN_DIR/hsed" ]; then
    echo "error: expected binaries were not produced in $BIN_DIR" >&2
    exit 1
fi

echo "==> Assembling $PKG $VERSION for $ARCH"
rm -rf "$PKGROOT"
mkdir -p \
    "$PKGROOT/DEBIAN" \
    "$PKGROOT/usr/sbin" \
    "$PKGROOT/usr/bin" \
    "$PKGROOT/usr/share/doc/hsed" \
    "$PKGROOT/lib/systemd/system"
# Parent directories may carry setgid/default ACL bits; Debian package trees
# should use ordinary directory permissions before dpkg-deb inspects them.
find "$PKGROOT" -type d -exec chmod 755 {} +
find "$PKGROOT" -type d -exec chmod g-s {} +

install -m 755 "$BIN_DIR/hsedd" "$PKGROOT/usr/sbin/hsedd"
install -m 755 "$BIN_DIR/hsed" "$PKGROOT/usr/bin/hsed"
install -m 644 "$ROOT/backend/systemd/hsed.service" "$PKGROOT/lib/systemd/system/hsed.service"
install -m 644 "$ROOT/README.md" "$PKGROOT/usr/share/doc/hsed/README.md"

cp "$CONTROL" "$PKGROOT/DEBIAN/control"
cp "$STATIC/DEBIAN/postinst" "$PKGROOT/DEBIAN/postinst"
cp "$STATIC/DEBIAN/postrm" "$PKGROOT/DEBIAN/postrm"
chmod 755 "$PKGROOT/DEBIAN/postinst" "$PKGROOT/DEBIAN/postrm"
chmod 644 "$PKGROOT/DEBIAN/control"

sed -i "s/^Architecture:.*/Architecture: $ARCH/" "$PKGROOT/DEBIAN/control"
SIZE_KB="$(du -sk --exclude=DEBIAN "$PKGROOT" | awk '{ print $1 }')"
if grep -q '^Installed-Size:' "$PKGROOT/DEBIAN/control"; then
    sed -i "s/^Installed-Size:.*/Installed-Size: $SIZE_KB/" "$PKGROOT/DEBIAN/control"
else
    sed -i "/^Priority:/a Installed-Size: $SIZE_KB" "$PKGROOT/DEBIAN/control"
fi

echo "==> Building $DEB"
rm -f "$DEB"
dpkg-deb --build --root-owner-group "$PKGROOT" "$DEB"

echo "==> Done: $DEB"
dpkg-deb --info "$DEB"
