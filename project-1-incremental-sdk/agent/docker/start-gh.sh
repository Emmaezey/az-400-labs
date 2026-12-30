#!/bin/bash
# Registers and runs a GitHub Actions self-hosted runner with the labels the workflow asks for.
set -euo pipefail
: "${GH_REPO_URL:?set GH_REPO_URL, e.g. https://github.com/<you>/az400-project1}"
: "${GH_RUNNER_TOKEN:?set GH_RUNNER_TOKEN (repo Settings > Actions > Runners > New self-hosted runner)}"
cd /runner

VERSION=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | jq -r .tag_name | sed 's/^v//')
echo "Downloading actions runner $VERSION"
curl -fsSL "https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-x64-${VERSION}.tar.gz" | tar -xz

TOKEN="$GH_RUNNER_TOKEN"; unset GH_RUNNER_TOKEN
trap './config.sh remove --token "$TOKEN" || true; exit 0' EXIT INT TERM

./config.sh --unattended --url "$GH_REPO_URL" --token "$TOKEN" \
  --name "docker-$(hostname)" --labels "fabrikam-sdk" --work /runner/_work --replace
./run.sh & wait $!
