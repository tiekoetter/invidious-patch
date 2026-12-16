#!/usr/bin/env bash
set -euo pipefail

if [[ "${SSH_ORIGINAL_COMMAND:-}" != "git-upload-pack '/invidious.git'" ]]; then
  echo "Only read-only access to /invidious.git is allowed." >&2
  exit 1
fi

mirror="$HOME/invidious.git"
exec 9>"$HOME/invidious-mirror.lock"
flock -x 9
git --git-dir="$mirror" remote update --prune
exec git upload-pack --strict "$mirror"
