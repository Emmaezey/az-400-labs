#!/usr/bin/env bash
# Reads a detailed MSBuild log and reports how many projects were actually compiled
# versus skipped because their outputs were already up to date (incremental build).
# Usage: show-incremental-stats.sh <build.log>
set -euo pipefail
LOG="${1:?path to detailed msbuild log}"
COMPILED=$(grep -c 'Task "Csc"' "$LOG" || true)
SKIPPED=$(grep -c 'Skipping target "CoreCompile" because all output files are up-to-date' "$LOG" || true)
echo "Projects compiled          : $COMPILED"
echo "Projects skipped (up to date): $SKIPPED"
if [ "$COMPILED" -eq 0 ] && [ "$SKIPPED" -gt 0 ]; then MODE="fully-incremental"
elif [ "$SKIPPED" -gt 0 ]; then MODE="partially-incremental"
else MODE="full-build"; fi
echo "Build mode                 : $MODE"
# Surface the result in Azure Pipelines / GitHub Actions when running there.
if [ -n "${TF_BUILD:-}" ]; then
  echo "##vso[build.addbuildtag]$MODE"
  echo "##vso[task.setvariable variable=BuildMode]$MODE"
fi
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  printf '### Incremental build\n| Compiled | Skipped | Mode |\n|---|---|---|\n| %s | %s | %s |\n' \
    "$COMPILED" "$SKIPPED" "$MODE" >> "$GITHUB_STEP_SUMMARY"
fi
