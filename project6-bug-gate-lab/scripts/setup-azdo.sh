#!/usr/bin/env bash
# Creates the Azure DevOps pieces for the Project 6 lab:
#   - Shared query "Shared Queries/Active Bugs" (prints its ID for bugQueryId)
#   - Environment "p6-production"
#   - Optional: one test Bug so you can watch the gate fail
#
# Needs: curl, jq, and a PAT with scopes Work Items (Read & write) and Environment (Read & manage).
# Usage:
#   export AZDO_ORG=myorg AZDO_PROJECT=Project6 AZDO_PAT=xxxxx
#   ./scripts/setup-azdo.sh            # query + environment
#   ./scripts/setup-azdo.sh --add-bug  # also create an active Bug
set -euo pipefail
: "${AZDO_ORG:?set AZDO_ORG}"; : "${AZDO_PROJECT:?set AZDO_PROJECT}"; : "${AZDO_PAT:?set AZDO_PAT}"

API="https://dev.azure.com/${AZDO_ORG}/$(jq -rn --arg p "$AZDO_PROJECT" '$p|@uri')/_apis"
AUTH=(-u ":${AZDO_PAT}")
DIR="$(cd "$(dirname "$0")/.." && pwd)"
WIQL="$(tr '\n' ' ' < "$DIR/queries/active-bugs.wiql")"

echo "==> Creating shared query 'Active Bugs'"
QUERY_JSON=$(jq -n --arg w "$WIQL" '{name:"Active Bugs", wiql:$w}')
RESP=$(curl -sS "${AUTH[@]}" -H "Content-Type: application/json" \
  -X POST "$API/wit/queries/Shared%20Queries?api-version=7.1" -d "$QUERY_JSON")
QUERY_ID=$(echo "$RESP" | jq -r '.id // empty')
if [[ -z "$QUERY_ID" ]]; then
  # Already exists? Look it up.
  QUERY_ID=$(curl -sS "${AUTH[@]}" "$API/wit/queries/Shared%20Queries/Active%20Bugs?api-version=7.1" | jq -r '.id // empty')
fi
[[ -n "$QUERY_ID" ]] || { echo "Could not create or find the query: $RESP"; exit 1; }
echo "    bugQueryId = $QUERY_ID"

echo "==> Creating environment 'p6-production'"
curl -sS "${AUTH[@]}" -H "Content-Type: application/json" \
  -X POST "$API/distributedtask/environments?api-version=7.1-preview.1" \
  -d '{"name":"p6-production","description":"Project 6 lab - deploy only when active bugs = 0"}' \
  | jq -r '"    environment id = \(.id // "already exists or failed: \(.message)")"'

if [[ "${1:-}" == "--add-bug" ]]; then
  echo "==> Creating a test Bug"
  curl -sS "${AUTH[@]}" -H "Content-Type: application/json-patch+json" \
    -X POST "$API/wit/workitems/\$Bug?api-version=7.1" \
    -d '[{"op":"add","path":"/fields/System.Title","value":"Lab: login button throws 500"}]' \
    | jq -r '"    Bug #\(.id) state=\(.fields["System.State"])"'
fi

echo "==> Current active bug count:"
curl -sS "${AUTH[@]}" "$API/wit/wiql/${QUERY_ID}?api-version=7.1" | jq '.workItems | length'
