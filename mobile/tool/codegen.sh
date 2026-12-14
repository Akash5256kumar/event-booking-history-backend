#!/usr/bin/env bash
# Locked build_runner (guide §12): parallel terminals/agents must not run build_runner
# at the same time — they would corrupt .dart_tool/build.
set -euo pipefail
cd "$(dirname "$0")/.."

LOCK_DIR=".dart_tool/codegen.lock"
STALE_SECONDS=${CODEGEN_STALE_SECONDS:-900}
WAIT_SECONDS=${CODEGEN_WAIT_SECONDS:-1200}
mkdir -p .dart_tool

waited=0
until mkdir "$LOCK_DIR" 2>/dev/null; do
  if [ -d "$LOCK_DIR" ]; then
    now=$(date +%s)
    created=$(stat -f %m "$LOCK_DIR" 2>/dev/null || stat -c %Y "$LOCK_DIR" 2>/dev/null || echo "$now")
    if [ $((now - created)) -gt "$STALE_SECONDS" ]; then
      echo "codegen: removing stale lock ($((now - created))s old)"
      rm -rf "$LOCK_DIR"
      continue
    fi
  fi
  if [ "$waited" -ge "$WAIT_SECONDS" ]; then
    echo "codegen: timed out waiting for lock $LOCK_DIR" >&2
    exit 1
  fi
  [ $((waited % 10)) -eq 0 ] && echo "codegen: waiting for another build_runner to finish…"
  sleep 2
  waited=$((waited + 2))
done
trap 'rm -rf "$LOCK_DIR"' EXIT INT TERM

dart run build_runner build "$@"
