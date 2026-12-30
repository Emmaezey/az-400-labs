#!/usr/bin/env bash
# Project2 lab setup with the Azure DevOps CLI (alternative to ../terraform).
#
# Prereqs: az CLI + "az extension add --name azure-devops", git, curl, jq
# Required env:
#   ORG_URL                 e.g. https://dev.azure.com/contoso-lab
#   AZURE_DEVOPS_EXT_PAT    a PAT (Full access is simplest for a throwaway lab org)
# Optional env:
#   UPSTREAM_PROJECT (Project2)  TEAM2_PROJECT (Team2-Sandbox)
#   TEAM2_MEMBERS  space-separated emails to put in the Team2 group
set -euo pipefail

: "${ORG_URL:?set ORG_URL}"
: "${AZURE_DEVOPS_EXT_PAT:?set AZURE_DEVOPS_EXT_PAT}"
UPSTREAM_PROJECT="${UPSTREAM_PROJECT:-Project2}"
TEAM2_PROJECT="${TEAM2_PROJECT:-Team2-Sandbox}"
REPO="inventory-api"
FORK="inventory-api-fork"
PIPELINE="inventory-api-ci"
FORK_PIPELINE="inventory-api-fork-ci"
LAB_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Security namespaces and permission bits (see README "Permission bits").
NS_GIT=2e9eb7ed-3c0a-47d4-87c1-0ffdd275fd87
NS_PROJECT=52d39943-cb85-4d7f-8fa8-c6baac873819
NS_BUILD=33344d9c-fc72-4d6f-aba5-fa317101a7e9
GIT_READ=2; GIT_CONTRIBUTE=4; GIT_FORCEPUSH=8; GIT_CREATEBRANCH=16; GIT_PR_CONTRIBUTE=16384
GIT_POLICY_EXEMPT=128; GIT_EDIT_POLICIES=2048; GIT_PR_BYPASS=32768
PROJECT_GENERIC_READ=1
BUILD_VIEW=128

az devops configure --defaults organization="$ORG_URL"
api() { curl -fsS -u ":$AZURE_DEVOPS_EXT_PAT" -H "Content-Type: application/json" "$@"; }

echo "== 1. Projects"
for p in "$UPSTREAM_PROJECT" "$TEAM2_PROJECT"; do
  az devops project show --project "$p" >/dev/null 2>&1 \
    || az devops project create --name "$p" --visibility private --source-control git --process Agile >/dev/null
done
UP_ID=$(az devops project show --project "$UPSTREAM_PROJECT" --query id -o tsv)
T2_ID=$(az devops project show --project "$TEAM2_PROJECT" --query id -o tsv)

echo "== 2. Upstream repo + seed code"
az repos show --repository "$REPO" --project "$UPSTREAM_PROJECT" >/dev/null 2>&1 \
  || az repos create --name "$REPO" --project "$UPSTREAM_PROJECT" >/dev/null
REPO_ID=$(az repos show --repository "$REPO" --project "$UPSTREAM_PROJECT" --query id -o tsv)
REMOTE=$(az repos show --repository "$REPO" --project "$UPSTREAM_PROJECT" --query remoteUrl -o tsv)

WORK=$(mktemp -d)
cp -r "$LAB_DIR/app" "$LAB_DIR/pipelines" "$LAB_DIR/.gitignore" "$WORK/"
cp "$LAB_DIR/README.md" "$WORK/README.md"
( cd "$WORK"
  git init -q -b main
  git add . && git -c user.name="lab-setup" -c user.email="lab@example.com" commit -qm "Seed inventory-api"
  AUTH=$(printf ':%s' "$AZURE_DEVOPS_EXT_PAT" | base64 | tr -d '\n')
  git -c http.extraHeader="Authorization: Basic $AUTH" push -q "$REMOTE" main || echo "(main already exists, skipping push)"
)
rm -rf "$WORK"

echo "== 3. Pipeline"
PIPE_ID=$(az pipelines list --project "$UPSTREAM_PROJECT" --query "[?name=='$PIPELINE'].id | [0]" -o tsv)
if [ -z "$PIPE_ID" ]; then
  PIPE_ID=$(az pipelines create --name "$PIPELINE" --project "$UPSTREAM_PROJECT" \
    --repository "$REPO" --repository-type tfsgit --branch main \
    --yml-path pipelines/pr-validation.yml --skip-first-run true --query id -o tsv)
fi

# ONE definition of the build policy, used for Project2 and for the fork.
apply_build_policy() { # project repoId pipelineId displayName
  az repos policy build create --project "$1" --repository-id "$2" --branch main \
    --build-definition-id "$3" --display-name "$4" \
    --blocking true --enabled true \
    --manual-queue-only false --queue-on-source-update-only true --valid-duration 720 >/dev/null
}
apply_reviewer_policy() { # project repoId
  az repos policy approver-count create --project "$1" --repository-id "$2" --branch main \
    --minimum-approver-count 1 --creator-vote-counts false \
    --allow-downvotes false --reset-on-source-push true \
    --blocking true --enabled true >/dev/null
}

echo "== 4. Branch policies on main (the automatic build policy)"
apply_build_policy "$UPSTREAM_PROJECT" "$REPO_ID" "$PIPE_ID" "PR build must pass"
apply_reviewer_policy "$UPSTREAM_PROJECT" "$REPO_ID"

echo "== 5. Team2 group (lives in Team2's own project)"
T2_DESC=$(az devops security group list --project "$TEAM2_PROJECT" \
  --query "graphGroups[?displayName=='Team2'].descriptor | [0]" -o tsv)
if [ -z "$T2_DESC" ]; then
  T2_DESC=$(az devops security group create --project "$TEAM2_PROJECT" --name Team2 \
    --description "Independent developers. No contribute rights in $UPSTREAM_PROJECT." --query descriptor -o tsv)
fi
CONTRIB_DESC=$(az devops security group list --project "$TEAM2_PROJECT" \
  --query "graphGroups[?displayName=='Contributors'].descriptor | [0]" -o tsv)
az devops security group membership add --group-id "$CONTRIB_DESC" --member-id "$T2_DESC" >/dev/null 2>&1 || true
for m in ${TEAM2_MEMBERS:-}; do
  az devops user show --user "$m" >/dev/null 2>&1 || az devops user add --email-id "$m" --license-type express --send-email-invite false >/dev/null
  az devops security group membership add --group-id "$T2_DESC" --member-id "$m" >/dev/null 2>&1 || true
done

echo "== 6. Least privilege for Team2 in $UPSTREAM_PROJECT"
az devops security permission update --namespace-id "$NS_PROJECT" --subject "$T2_DESC" \
  --token "\$PROJECT:vstfs:///Classification/TeamProject/$UP_ID" --allow-bit $PROJECT_GENERIC_READ >/dev/null
az devops security permission update --namespace-id "$NS_GIT" --subject "$T2_DESC" \
  --token "repoV2/$UP_ID/$REPO_ID" \
  --allow-bit $((GIT_READ + GIT_PR_CONTRIBUTE)) \
  --deny-bit  $((GIT_CONTRIBUTE + GIT_CREATEBRANCH + GIT_FORCEPUSH)) >/dev/null
az devops security permission update --namespace-id "$NS_BUILD" --subject "$T2_DESC" \
  --token "$UP_ID/$PIPE_ID" --allow-bit $BUILD_VIEW >/dev/null

echo "== 7. Fork into $TEAM2_PROJECT (REST API: the CLI has no fork command)"
if ! az repos show --repository "$FORK" --project "$TEAM2_PROJECT" >/dev/null 2>&1; then
  api -X POST "$ORG_URL/$T2_ID/_apis/git/repositories?sourceRef=refs/heads/main&api-version=7.1" \
    -d "$(jq -n --arg n "$FORK" --arg t "$T2_ID" --arg r "$REPO_ID" --arg u "$UP_ID" \
          '{name:$n, project:{id:$t}, parentRepository:{id:$r, project:{id:$u}}}')" >/dev/null
fi
FORK_URL=$(az repos show --repository "$FORK" --project "$TEAM2_PROJECT" --query remoteUrl -o tsv)
FORK_ID=$(az repos show --repository "$FORK" --project "$TEAM2_PROJECT" --query id -o tsv)

echo "== 8. Same build policy on the fork (branch policies are not inherited by forks)"
FORK_PIPE_ID=$(az pipelines list --project "$TEAM2_PROJECT" --query "[?name=='$FORK_PIPELINE'].id | [0]" -o tsv)
if [ -z "$FORK_PIPE_ID" ]; then
  FORK_PIPE_ID=$(az pipelines create --name "$FORK_PIPELINE" --project "$TEAM2_PROJECT" \
    --repository "$FORK" --repository-type tfsgit --branch main \
    --yml-path pipelines/fork-validation.yml --skip-first-run true --query id -o tsv)
fi
apply_build_policy "$TEAM2_PROJECT" "$FORK_ID" "$FORK_PIPE_ID" "PR build must pass (mirrors $UPSTREAM_PROJECT)"
apply_reviewer_policy "$TEAM2_PROJECT" "$FORK_ID"
# Team2 can't switch those policies off or bypass them.
az devops security permission update --namespace-id "$NS_GIT" --subject "$T2_DESC" \
  --token "repoV2/$T2_ID/$FORK_ID" --deny-bit $((GIT_POLICY_EXEMPT + GIT_EDIT_POLICIES + GIT_PR_BYPASS)) >/dev/null

cat <<MSG

Done.
  Upstream repo : $REMOTE
  Fork (Team2)  : $FORK_URL
  Pipeline id   : $PIPE_ID (upstream), $FORK_PIPE_ID (fork)
Next: README.md, "Part 3: Be Team2".
MSG
