#!/usr/bin/env bash
# Creates Project5 in Azure DevOps, an Azure Repos Git repo, the YAML pipeline,
# and a PR build-validation policy that uses the same /folder1 exclusion.
#
# Prereqs: az CLI + azure-devops extension (az extension add --name azure-devops), git.
# Auth:    export AZURE_DEVOPS_EXT_PAT=<PAT with Code (R/W), Build (R/Execute), Project (R/W), Policy (R/W)>
# Usage:   ORG_URL=https://dev.azure.com/<your-org> ./scripts/setup-azdo.sh
set -euo pipefail

: "${ORG_URL:?Set ORG_URL, e.g. https://dev.azure.com/myorg}"
: "${AZURE_DEVOPS_EXT_PAT:?Set AZURE_DEVOPS_EXT_PAT to a personal access token}"
PROJECT="${PROJECT:-Project5}"
REPO="${REPO:-project5-repo}"
PIPELINE="${PIPELINE:-project5-ci}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

az devops configure --defaults organization="$ORG_URL" project="$PROJECT"

echo "==> Project $PROJECT"
az devops project show --project "$PROJECT" >/dev/null 2>&1 \
  || az devops project create --name "$PROJECT" --source-control git --visibility private -o none

echo "==> Repo $REPO"
az repos show --repository "$REPO" >/dev/null 2>&1 || az repos create --name "$REPO" -o none
REPO_ID=$(az repos show --repository "$REPO" --query id -o tsv)
REMOTE=$(az repos show --repository "$REPO" --query remoteUrl -o tsv)

echo "==> Push lab files to main"
AUTH="AUTHORIZATION: basic $(printf ':%s' "$AZURE_DEVOPS_EXT_PAT" | base64 | tr -d '\n')"
cd "$ROOT"
[ -d .git ] || { git init -q -b main; git add -A; git commit -qm "Initial Project5 lab"; }
git remote get-url azdo >/dev/null 2>&1 || git remote add azdo "$REMOTE"
git -c http.extraheader="$AUTH" push -u azdo main

echo "==> Pipeline $PIPELINE"
if ! az pipelines show --name "$PIPELINE" >/dev/null 2>&1; then
  az pipelines create --name "$PIPELINE" --repository "$REPO" --repository-type tfsgit \
    --branch main --yml-path azure-pipelines.yml --skip-first-run true -o none
fi
PIPELINE_ID=$(az pipelines show --name "$PIPELINE" --query id -o tsv)

echo "==> Build validation policy on main (PRs), excluding /folder1"
# Branch-policy path filters use a leading slash, ';' separators and '!' for exclusions.
if [ -z "$(az repos policy list --repository-id "$REPO_ID" --branch main --query "[?type.displayName=='Build']" -o tsv)" ]; then
  az repos policy build create --repository-id "$REPO_ID" --branch main \
    --build-definition-id "$PIPELINE_ID" --display-name "Project5 PR validation" \
    --path-filter "/*;!/folder1/*" --blocking true --enabled true \
    --manual-queue-only false --queue-on-source-update-only false --valid-duration 720 -o none
fi

cat <<MSG

Done.
  Repo:     $REMOTE
  Pipeline: $ORG_URL/$PROJECT/_build?definitionId=$PIPELINE_ID
Note: main now requires a PR (the build policy blocks direct pushes).
Next:     ./scripts/test-trigger.sh azdo
MSG
