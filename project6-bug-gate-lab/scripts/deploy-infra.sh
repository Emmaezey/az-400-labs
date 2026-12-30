#!/usr/bin/env bash
# Deploys the App Service target with Bicep (default) or Terraform.
# Usage: ./scripts/deploy-infra.sh [bicep|terraform]   (run `az login` first)
set -euo pipefail
TOOL="${1:-bicep}"
RG="${RG:-rg-az400-p6}"
LOCATION="${LOCATION:-eastus}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"

if [[ "$TOOL" == "bicep" ]]; then
  az group create -n "$RG" -l "$LOCATION" -o none
  az deployment group create -g "$RG" -f "$DIR/infra/bicep/main.bicep" \
    -p "$DIR/infra/bicep/main.bicepparam" \
    --query "properties.outputs" -o jsonc
else
  export ARM_SUBSCRIPTION_ID="${ARM_SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
  cd "$DIR/infra/terraform"
  terraform init -input=false
  terraform apply -auto-approve -var "resource_group_name=$RG" -var "location=$LOCATION"
  terraform output
fi
echo "Put webAppName into pipelines/azure-pipelines.yml"
