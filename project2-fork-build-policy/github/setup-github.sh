#!/usr/bin/env bash
# GitHub version of Project2: an upstream repo with a ruleset on main that
# requires the "validate" check (the build policy) and 1 approval.
# Team2 = any GitHub account that is NOT a collaborator. They fork and open a PR.
#
# Prereqs: gh CLI logged in (gh auth login), git
# Usage:   ./setup-github.sh <owner> [repo-name]
set -euo pipefail
OWNER="${1:?usage: $0 <owner> [repo-name]}"
REPO="${2:-inventory-api}"
LAB_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Forks of private user repos are limited, so the lab repo is public.
gh repo view "$OWNER/$REPO" >/dev/null 2>&1 || gh repo create "$OWNER/$REPO" --public \
  --description "AZ-400 Project2 lab: fork + PR + required build check"

WORK=$(mktemp -d)
cp -r "$LAB_DIR/app" "$LAB_DIR/pipelines" "$LAB_DIR/.github" "$LAB_DIR/.gitignore" "$LAB_DIR/README.md" "$WORK/"
( cd "$WORK"
  git init -q -b main && git add . && git commit -qm "Seed inventory-api"
  git push -q "https://github.com/$OWNER/$REPO.git" main || echo "(main already exists)"
)
rm -rf "$WORK"

# Let the first workflow run register the "validate" check name.
echo "Waiting 60s for the first workflow run..."; sleep 60

# Ruleset = branch protection. Require the PR check and one approval.
gh api -X POST "repos/$OWNER/$REPO/rulesets" --input - <<JSON
{
  "name": "main-build-policy",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "pull_request",
      "parameters": {
        "required_approving_review_count": 1,
        "dismiss_stale_reviews_on_push": true,
        "require_code_owner_review": false,
        "require_last_push_approval": false,
        "required_review_thread_resolution": false } },
    { "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": true,
        "required_status_checks": [ { "context": "validate" } ] } },
    { "type": "non_fast_forward" },
    { "type": "deletion" }
  ]
}
JSON

# Require approval before running workflows for outside contributors' fork PRs.
gh api -X PUT "repos/$OWNER/$REPO/actions/permissions/fork-pr-contributor-approval" \
  -f approval_policy=first_time_contributors >/dev/null 2>&1 \
  || echo "(set Settings > Actions > 'Approval for running fork pull request workflows' by hand)"

echo "Done: https://github.com/$OWNER/$REPO  (Settings > Rules > Rulesets to inspect)"
