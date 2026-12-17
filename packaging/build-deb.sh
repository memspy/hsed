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


if [ -n "${BACKEND_CC:-}" ]; then
    make -C "$ROOT" build \
        ARCH="$ARCH" GO="$GO" BACKEND_CC="$BACKEND_CC" DIST_DIR="$DIST_DIR"