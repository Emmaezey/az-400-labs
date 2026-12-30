#!/usr/bin/env bash
# Builds the fictional Fabrikam Barcode SDK and packages it the way a vendor would ship it:
# a versioned tarball containing lib/Fabrikam.Barcode.dll. The tarball is what gets
# installed on the self-hosted agent (Docker image, Azure VM, or Azure Artifacts Universal Package).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="3.2.0"
OUT="$ROOT/vendor-sdk/dist"
STAGE="$(mktemp -d)"

dotnet build "$ROOT/vendor-sdk/src/Fabrikam.Barcode/Fabrikam.Barcode.csproj" -c Release -o "$STAGE/lib" -nologo
rm -f "$STAGE/lib/"*.deps.json "$STAGE/lib/"*.pdb
echo "$VERSION" > "$STAGE/VERSION"
cat > "$STAGE/LICENSE.txt" <<'LIC'
Fabrikam Barcode SDK (fictional). Licensed per build machine. Do not commit to source control.
LIC

mkdir -p "$OUT"
tar -czf "$OUT/fabrikam-barcode-sdk-$VERSION.tar.gz" -C "$STAGE" .
rm -rf "$STAGE"
echo "Created $OUT/fabrikam-barcode-sdk-$VERSION.tar.gz"
