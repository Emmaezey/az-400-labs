#!/usr/bin/env bash
# Installs the vendor SDK tarball on a build machine and prints the FABRIKAM_SDK_HOME to use.
# Usage: sudo ./install-vendor-sdk.sh fabrikam-barcode-sdk-3.2.0.tar.gz [/opt/fabrikam/barcode-sdk]
set -euo pipefail
TARBALL="${1:?path to fabrikam-barcode-sdk-<version>.tar.gz}"
PREFIX="${2:-/opt/fabrikam/barcode-sdk}"
TMP="$(mktemp -d)"
tar -xzf "$TARBALL" -C "$TMP"
VERSION="$(cat "$TMP/VERSION")"
mkdir -p "$PREFIX/$VERSION"
cp -r "$TMP"/. "$PREFIX/$VERSION/"
ln -sfn "$PREFIX/$VERSION" "$PREFIX/current"
rm -rf "$TMP"
echo "Installed Fabrikam Barcode SDK $VERSION -> $PREFIX/current"
echo "export FABRIKAM_SDK_HOME=$PREFIX/current"
