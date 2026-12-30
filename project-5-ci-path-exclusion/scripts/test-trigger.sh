#!/usr/bin/env bash
# Pushes five test commits to a feature branch, one push each, then checks which
# commits started a CI run. Proves the /folder1 exclusion end to end.
#
# Usage: ./scripts/test-trigger.sh azdo     (after setup-azdo.sh; needs AZURE_DEVOPS_EXT_PAT)
#        ./scripts/test-trigger.sh github   (after setup-github.sh)
set -euo pipefail
TARGET="${1:?usage: test-trigger.sh azdo|github}"
BRANCH="feature/trigger-test-$(date +%s)"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

case "$TARGET" in
  azdo)
    REMOTE=azdo
    PIPELINE_ID=$(az pipelines show --name "${PIPELINE:-project5-ci}" --query id -o tsv)
    AUTH="AUTHORIZATION: basic $(printf ':%s' "$AZURE_DEVOPS_EXT_PAT" | base64 | tr -d '\n')"
    push()     { git -c http.extraheader="$AUTH" push -q "$REMOTE" "HEAD:refs/heads/$BRANCH"; }
    ran_shas() { az pipelines runs list --pipeline-ids "$PIPELINE_ID" --branch "refs/heads/$BRANCH" \
                   --query "[].sourceVersion" -o tsv; } ;;
  github)
    REMOTE=github
    push()     { git push -q "$REMOTE" "HEAD:refs/heads/$BRANCH"; }
    ran_shas() { gh run list --repo "$(git remote get-url github | sed -E 's#.*github.com/##; s#\.git$##')" \
                   --branch "$BRANCH" --json headSha --jq '.[].headSha'; } ;;
  *) echo "unknown target $TARGET"; exit 1 ;;
esac

git switch -q -c "$BRANCH"
# Create the branch on the server first, so test 1 is judged on its own diff and not as a "new branch" push.
push; sleep 20
declare -a NAMES SHAS EXPECT

step() {  # step "<name>" <expect: RUN|SKIP> "<commit message>" files...
  local name=$1 expect=$2 msg=$3; shift 3
  for f in "$@"; do echo "$name $(date -u +%FT%TZ)" >> "$f"; done
  git add "$@"; git commit -qm "$msg"; push
  NAMES+=("$name"); SHAS+=("$(git rev-parse HEAD)"); EXPECT+=("$expect")
  echo "pushed: $name"; sleep 20   # one push per commit so each is evaluated alone
}

step "1 folder1 only"            SKIP "test: change folder1 only"        folder1/notes.txt
step "2 app code"                RUN  "test: change app"                 app/app.py
step "3 docs (not excluded)"     RUN  "test: change docs"                docs/architecture.md
step "4 folder1 + app together"  RUN  "test: change folder1 and app"     folder1/notes.txt app/app.py
step "5 app with [skip ci]"      SKIP "test: change app [skip ci]"       app/app.py

echo "Waiting 90s for CI to register runs..."; sleep 90
RAN="$(ran_shas || true)"

fail=0
printf '\n%-28s %-8s %-8s %s\n' TEST EXPECTED ACTUAL RESULT
for i in "${!NAMES[@]}"; do
  actual=SKIP; grep -q "${SHAS[$i]}" <<<"$RAN" && actual=RUN
  res=PASS; [ "$actual" = "${EXPECT[$i]}" ] || { res=FAIL; fail=1; }
  printf '%-28s %-8s %-8s %s\n' "${NAMES[$i]}" "${EXPECT[$i]}" "$actual" "$res"
done
git switch -q main
exit $fail
