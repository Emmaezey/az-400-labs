# Local self-hosted build agent for Project 1 (free practice before using Azure).
# One image, two modes: Azure Pipelines agent (start-azp.sh) or GitHub Actions runner (start-gh.sh).
# Build from the lab root:  docker compose -f agent/docker/compose.yaml build

# ---- Stage 1: produce the vendor SDK "installer" (stands in for the vendor's download) ----
FROM mcr.microsoft.com/dotnet/sdk:10.0-noble AS sdk-package
WORKDIR /src
COPY vendor-sdk/src vendor-sdk/src
COPY scripts/package-vendor-sdk.sh scripts/
RUN bash scripts/package-vendor-sdk.sh

# ---- Stage 2: the agent image = Ubuntu 24.04 + .NET 10 SDK + Fabrikam SDK ----
FROM mcr.microsoft.com/dotnet/sdk:10.0-noble
ENV TARGETARCH=linux-x64 \
    DOTNET_CLI_TELEMETRY_OPTOUT=1 \
    DOTNET_NOLOGO=1 \
    FABRIKAM_SDK_HOME=/opt/fabrikam/barcode-sdk/current

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl git jq ca-certificates libicu74 \
 && rm -rf /var/lib/apt/lists/*

# Install the third-party SDK exactly like the Packer image does
COPY --from=sdk-package /src/vendor-sdk/dist/*.tar.gz /tmp/sdk.tar.gz
COPY scripts/install-vendor-sdk.sh /tmp/install-vendor-sdk.sh
RUN bash /tmp/install-vendor-sdk.sh /tmp/sdk.tar.gz /opt/fabrikam/barcode-sdk \
 && rm /tmp/sdk.tar.gz /tmp/install-vendor-sdk.sh

COPY agent/docker/start-azp.sh agent/docker/start-gh.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/start-*.sh \
 && useradd -m -d /home/agent agent \
 && mkdir -p /azp /runner \
 && chown -R agent:agent /azp /runner

USER agent
ENTRYPOINT ["/usr/local/bin/start-azp.sh"]
