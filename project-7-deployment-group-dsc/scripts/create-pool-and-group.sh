#!/usr/bin/env bash
# create-pool-and-group.sh
#
# Creates, in Azure DevOps:
#   1. Deployment POOL  "Pool7"  (organization scope: Organization settings > Deployment pools)
#   2. Deployment GROUP "Group7" (project scope: Project7 > Pipelines > Deployment groups)
#      mapped to Pool7 by poolId.
#
# This is exactly the exam statement: "a target deployment group named Group7 that maps to Pool7".
#
# Usage:
#   export AZDO_ORG_URL=https://dev.azure.com/yourorg
#   export AZDO_PROJECT=Project7
#   export AZDO_PAT=xxxxx            # scopes: Deployment Groups (Read & manage), Project and Team (Read)
#   ./create-pool-and-group.sh
set -euo pipefail

ORG="${AZDO_ORG_URL%/}"
PROJECT="${AZDO_PROJECT:-Project7}"
POOL_NAME="${POOL_NAME:-Pool7}"
GROUP_NAME="${GROUP_NAME:-Group7}"
API="api-version=7.1"
AUTH=(-u ":${AZDO_PAT}" -H "Content-Type: application/json")

echo "==> Looking for deployment pool '${POOL_NAME}'"
POOL_ID=$(curl -sf "${AUTH[@]}" "${ORG}/_apis/distributedtask/pools?poolName=${POOL_NAME}&poolType=deployment&${API}" \
  | jq -r '.value[0].id // empty')

if [[ -z "${POOL_ID}" ]]; then
  echo "==> Creating deployment pool '${POOL_NAME}'"
  POOL_ID=$(curl -sf "${AUTH[@]}" -X POST "${ORG}/_apis/distributedtask/pools?${API}" \
    -d "{\"name\":\"${POOL_NAME}\",\"poolType\":\"deployment\",\"autoProvision\":false}" \
    | jq -r '.id')
fi
echo "    Pool7 id = ${POOL_ID}"

echo "==> Looking for deployment group '${GROUP_NAME}' in '${PROJECT}'"
GROUP_ID=$(curl -sf "${AUTH[@]}" "${ORG}/${PROJECT}/_apis/distributedtask/deploymentgroups?name=${GROUP_NAME}&${API}" \
  | jq -r '.value[0].id // empty')

if [[ -z "${GROUP_ID}" ]]; then
  echo "==> Creating deployment group '${GROUP_NAME}' mapped to pool ${POOL_ID}"
  GROUP_ID=$(curl -sf "${AUTH[@]}" -X POST "${ORG}/${PROJECT}/_apis/distributedtask/deploymentgroups?${API}" \
    -d "{\"name\":\"${GROUP_NAME}\",\"description\":\"Project7 web servers kept in desired state by Azure Automation DSC\",\"poolId\":${POOL_ID}}" \
    | jq -r '.id')
fi

echo "==> Done. Deployment group '${GROUP_NAME}' (id ${GROUP_ID}) -> deployment pool '${POOL_NAME}' (id ${POOL_ID})"
echo "    Check: ${ORG}/${PROJECT}/_machinegroup"
