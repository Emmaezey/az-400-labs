#!/usr/bin/env bash
# Creates a private GitHub repo and pushes the lab so .github/workflows/ci.yml runs.
# Prereqs: gh CLI signed in (gh auth login), git.
# Usage:   GH_REPO=project5-path-exclusion ./scripts/setup-github.sh
set -euo pipefail
GH_REPO="${GH_REPO:-project5-path-exclusion}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
[ -d .git ] || { git init -q -b main; git add -A; git commit -qm "Initial Project5 lab"; }
OWNER=$(gh api user --jq .login)
gh repo view "$OWNER/$GH_REPO" >/dev/null 2>&1 || gh repo create "$GH_REPO" --private
git remote get-url github >/dev/null 2>&1 || git remote add github "https://github.com/$OWNER/$GH_REPO.git"
git push -u github main
echo "Actions: https://github.com/$OWNER/$GH_REPO/actions"
echo "Next:    ./scripts/test-trigger.sh github"
