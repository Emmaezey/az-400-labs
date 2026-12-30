#!/usr/bin/env bash
# Automates steps 4-8 of the README with the Azure DevOps CLI (minimise admin effort):
#   installs the SonarQube extension, creates the sc-sonarqube service connection,
#   creates the pipeline from YAML and adds the build-validation branch policy on main.
# Needs: az CLI + "az extension add --name azure-devops", and "az login" (or AZURE_DEVOPS_EXT_PAT).
# Usage: ORG=https://dev.azure.com/<org> PROJECT=Project3 SONAR_URL=http://host:9000 SONAR_TOKEN=<token> ./scripts/setup-azure-devops.sh
set -euo pipefail
: "${ORG:?}"; : "${PROJECT:?}"; : "${SONAR_URL:?}"; : "${SONAR_TOKEN:?}"
REPO="${REPO:-$PROJECT}"
az devops configure --defaults organization="$ORG" project="$PROJECT"

echo "1/4 Installing SonarQube extension (needs Project Collection Admin)"
az devops extension install --publisher-id SonarSource --extension-id sonarqube 2>/dev/null \
  || echo "   already installed"

echo "2/4 Creating service connection sc-sonarqube"
cfg=$(mktemp)
cat > "$cfg" <<JSON
{
  "name": "sc-sonarqube",
  "type": "sonarqube",
  "url": "$SONAR_URL",
  "authorization": { "scheme": "UsernamePassword",
                     "parameters": { "username": "$SONAR_TOKEN", "password": "" } },
  "isShared": false,
  "isReady": true
}
JSON
az devops service-endpoint create --service-endpoint-configuration "$cfg" -o none \
  || echo "   could not create it: add it in the UI (README step 5)"
rm -f "$cfg"

echo "3/4 Creating pipeline from pipelines/azure-pipelines.yml"
az pipelines create --name "Project3-SonarQube" --repository "$REPO" --repository-type tfsgit \
  --branch main --yml-path pipelines/azure-pipelines.yml --skip-first-run true -o none \
  || echo "   pipeline exists"
PIPELINE_ID=$(az pipelines show --name "Project3-SonarQube" --query id -o tsv)

echo "4/4 Build validation policy on main"
REPO_ID=$(az repos show --repository "$REPO" --query id -o tsv)
az repos policy build create --repository-id "$REPO_ID" --branch main \
  --build-definition-id "$PIPELINE_ID" --display-name "SonarQube quality gate" \
  --blocking true --enabled true --manual-queue-only false --queue-on-source-update-only false \
  --valid-duration 720 -o none || echo "   policy exists"

echo "Done. Run the pipeline once and approve its use of sc-sonarqube when prompted."
