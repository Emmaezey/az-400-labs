#!/bin/bash
# Registers and runs an Azure Pipelines agent. Adapted (simplified, PAT only) from
# https://learn.microsoft.com/azure/devops/pipelines/agents/docker
set -euo pipefail
: "${AZP_URL:?set AZP_URL, e.g. https://dev.azure.com/<org>}"
: "${AZP_TOKEN:?set AZP_TOKEN (PAT with Agent Pools: Read & manage)}"
AZP_POOL="${AZP_POOL:-Project1-Docker}"
AZP_AGENT_NAME="${AZP_AGENT_NAME:-docker-$(hostname)}"
cd /azp

# Keep the token out of the environment that pipeline jobs can see
TOKEN_FILE=/azp/.token
(umask 077 && printf '%s' "$AZP_TOKEN" > "$TOKEN_FILE")
unset AZP_TOKEN
export VSO_AGENT_IGNORE="AZP_TOKEN,AZP_TOKEN_FILE"

echo "1. Finding the latest agent package..."
URL=$(curl -fsSL -u "user:$(cat $TOKEN_FILE)" \
  "$AZP_URL/_apis/distributedtask/packages/agent?platform=$TARGETARCH&top=1" | jq -r '.value[0].downloadUrl')
[ -n "$URL" ] && [ "$URL" != "null" ] || { echo "Cannot find agent package: check AZP_URL and PAT"; exit 1; }

echo "2. Downloading $URL"
curl -fsSL "$URL" | tar -xz

cleanup() {
  echo "Removing agent registration..."
  ./config.sh remove --unattended --auth PAT --token "$(cat $TOKEN_FILE)" || true
}
trap 'cleanup; exit 0' EXIT INT TERM

echo "3. Configuring agent $AZP_AGENT_NAME in pool $AZP_POOL"
# Environment variables present now (FABRIKAM_SDK_HOME, DOTNET_*) are recorded
# as agent *capabilities*, which pipelines can match with "demands".
./config.sh --unattended --url "$AZP_URL" --auth PAT --token "$(cat $TOKEN_FILE)" \
  --pool "$AZP_POOL" --agent "$AZP_AGENT_NAME" --work /azp/_work --replace --acceptTeeEula

echo "4. Running agent (the _work folder is a Docker volume, so it survives restarts)"
./run.sh & wait $!
