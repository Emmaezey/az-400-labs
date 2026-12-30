#!/usr/bin/env bash
# Deletes both lab projects. Irreversible: the projects go to the recycle bin
# for 28 days, then are gone.
set -euo pipefail
: "${ORG_URL:?set ORG_URL}"
UPSTREAM_PROJECT="${UPSTREAM_PROJECT:-Project2}"
TEAM2_PROJECT="${TEAM2_PROJECT:-Team2-Sandbox}"
az devops configure --defaults organization="$ORG_URL"
read -r -p "Delete projects '$UPSTREAM_PROJECT' and '$TEAM2_PROJECT'? Type yes: " ok
[ "$ok" = "yes" ] || exit 1
# Delete Team2's project first: a repo with forks can't be deleted before them.
for p in "$TEAM2_PROJECT" "$UPSTREAM_PROJECT"; do
  id=$(az devops project show --project "$p" --query id -o tsv 2>/dev/null || true)
  [ -n "$id" ] && az devops project delete --id "$id" --yes && echo "deleted $p"
done
