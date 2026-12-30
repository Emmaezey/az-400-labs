#!/usr/bin/env bash
# Configures a fresh SonarQube for the lab through its Web API:
#   - changes the default admin password
#   - creates the project
#   - creates a strict quality gate "AZ400-Strict" and assigns it to the project
#   - creates an analysis token for pipelines and prints it
# Usage: SONAR_URL=http://host:9000 NEW_ADMIN_PASSWORD='S0me-Strong-Pass!' ./scripts/configure-sonarqube.sh
set -euo pipefail

: "${SONAR_URL:?set SONAR_URL, e.g. http://localhost:9000}"
: "${NEW_ADMIN_PASSWORD:?set NEW_ADMIN_PASSWORD (min 12 chars, upper, lower, digit, special)}"
PROJECT_KEY="${PROJECT_KEY:-az400-project3-inventory}"
PROJECT_NAME="${PROJECT_NAME:-AZ-400 Project 3 - Inventory}"
GATE="AZ400-Strict"

echo "Waiting for SonarQube at $SONAR_URL ..."
until curl -fs "$SONAR_URL/api/system/status" | grep -q '"status":"UP"'; do sleep 10; done

# First login uses admin/admin; change it once (ignore error if already changed)
curl -fs -u admin:admin -X POST "$SONAR_URL/api/users/change_password" \
  --data-urlencode login=admin --data-urlencode previousPassword=admin \
  --data-urlencode "password=$NEW_ADMIN_PASSWORD" >/dev/null \
  && echo "Admin password changed" || echo "Admin password already changed, continuing"

api() { curl -fsS -u "admin:$NEW_ADMIN_PASSWORD" -X POST "$SONAR_URL/api/$1" "${@:2}"; }

api projects/create --data-urlencode "project=$PROJECT_KEY" --data-urlencode "name=$PROJECT_NAME" >/dev/null \
  && echo "Project $PROJECT_KEY created" || echo "Project exists, continuing"

api qualitygates/create --data-urlencode "name=$GATE" >/dev/null \
  && echo "Quality gate $GATE created" || echo "Gate exists, continuing"

# Conditions apply to NEW code ("Clean as You Code")
for cond in "new_coverage LT 80" "new_duplicated_lines_density GT 3" \
            "new_violations GT 0" "new_security_hotspots_reviewed LT 100"; do
  set -- $cond
  api qualitygates/create_condition --data-urlencode "gateName=$GATE" \
    --data-urlencode "metric=$1" --data-urlencode "op=$2" --data-urlencode "error=$3" >/dev/null \
    && echo "  condition $cond" || echo "  condition $1 exists"
done

api qualitygates/select --data-urlencode "gateName=$GATE" --data-urlencode "projectKey=$PROJECT_KEY" >/dev/null
echo "Gate $GATE assigned to $PROJECT_KEY"

TOKEN=$(api user_tokens/generate --data-urlencode "name=pipeline-$(date +%s)" \
  --data-urlencode type=PROJECT_ANALYSIS_TOKEN --data-urlencode "projectKey=$PROJECT_KEY" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["token"])')
echo
echo "Analysis token (store it as a secret, it is shown only once):"
echo "$TOKEN"
