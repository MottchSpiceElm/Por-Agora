#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v gitleaks >/dev/null || { echo "Instale Gitleaks 8.24 ou superior." >&2; exit 1; }
if [[ -d .git || -f .git ]]; then
  stage=$(mktemp -d)
  trap 'find "$stage" -depth -delete' EXIT
  git checkout-index --all --prefix="$stage/"
  gitleaks dir --redact=100 --no-banner "$stage"
  if git rev-parse --verify HEAD >/dev/null 2>&1; then
    gitleaks git --log-opts="--all" --redact=100 --no-banner .
  fi
else
  gitleaks dir --redact=100 --no-banner .
fi
