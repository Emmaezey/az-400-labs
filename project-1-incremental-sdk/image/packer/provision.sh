#!/usr/bin/env bash
# Runs inside the Packer build VM as root.
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get upgrade -y
# Build prerequisites (git for checkout, libicu for .NET and the agent, jq/zip for scripts)
apt-get install -y --no-install-recommends ca-certificates curl git jq unzip zip libicu74

# .NET 10 SDK, installed system-wide
curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
bash /tmp/dotnet-install.sh --channel 10.0 --install-dir /usr/share/dotnet
ln -sf /usr/share/dotnet/dotnet /usr/bin/dotnet
echo 'DOTNET_ROOT=/usr/share/dotnet' >> /etc/environment
echo 'DOTNET_CLI_TELEMETRY_OPTOUT=1' >> /etc/environment
dotnet --info | head -5

# Third-party SDK: the reason this project needs its own agent image
bash /tmp/install-vendor-sdk.sh /tmp/fabrikam-sdk.tar.gz /opt/fabrikam/barcode-sdk
echo 'FABRIKAM_SDK_HOME=/opt/fabrikam/barcode-sdk/current' >> /etc/environment
test -f /opt/fabrikam/barcode-sdk/current/lib/Fabrikam.Barcode.dll

rm -f /tmp/fabrikam-sdk.tar.gz /tmp/install-vendor-sdk.sh /tmp/dotnet-install.sh
apt-get clean
