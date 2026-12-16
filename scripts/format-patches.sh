#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
checkout="${1:-$root/.work/invidious}"
patch_dir="$root/patches"

git -C "$checkout" rev-parse --verify wrapper-base >/dev/null
if [[ -n "$(git -C "$checkout" status --porcelain)" ]]; then
  echo "Commit or discard checkout changes before exporting patches." >&2
  exit 1
fi
if ! git -C "$checkout" merge-base --is-ancestor wrapper-base HEAD; then
  echo "Checkout HEAD is not descended from wrapper-base." >&2
  exit 1
fi
if [[ "$(git -C "$checkout" rev-parse HEAD)" == "$(git -C "$checkout" rev-parse wrapper-base)" ]]; then
  echo "No local commits to export." >&2
  exit 1
fi
if [[ -n "$(git -C "$checkout" rev-list --merges wrapper-base..HEAD)" ]]; then
  echo "Merge commits cannot be exported as a linear patch series." >&2
  exit 1
fi
shopt -s nullglob
existing=("$patch_dir"/*.patch)
if (( ${#existing[@]} )); then
  echo "Move existing patches out of $patch_dir before exporting; no files were changed." >&2
  exit 1
fi
git -C "$checkout" format-patch --output-directory "$patch_dir" wrapper-base..HEAD
