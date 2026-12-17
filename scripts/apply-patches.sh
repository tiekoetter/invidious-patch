#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_repo="$root/invidious/build"
variant=full
if [[ "${1:-}" == "--lite" ]]; then
  variant=lite
  shift
fi
if (( $# > 1 )); then
  echo "Usage: $0 [--lite] [checkout]" >&2
  exit 1
fi
if [[ "$variant" == lite ]]; then
  upstream_dir="$root/invidious/patches/invidious-lite"
  local_dir="$root/patches-lite"
  destination="${1:-$root/.work/invidious-lite}"
else
  upstream_dir="$root/invidious/patches/invidious"
  local_dir="$root/patches"
  destination="${1:-$root/.work/invidious}"
fi

if [[ -e "$destination" ]]; then
  echo "Destination already exists: $destination" >&2
  exit 1
fi
if ! git -C "$source_repo" rev-parse --git-dir >/dev/null 2>&1 || [[ ! -f "$source_repo/.git" ]]; then
  echo "Initialize the source first: git submodule update --init invidious && git -C invidious submodule update --init build" >&2
  exit 1
fi

base="$(git -C "$root/invidious" rev-parse HEAD:build)"
git -C "$source_repo" cat-file -e "$base^{commit}"
mkdir -p "$(dirname "$destination")"
git clone --quiet --no-hardlinks --no-checkout "$source_repo" "$destination"
git -C "$destination" checkout --quiet --detach "$base"
git -C "$destination" config wrapper.variant "$variant"
git -C "$destination" config wrapper.commit "$(git -C "$root" rev-parse --verify HEAD)"
git -C "$destination" config wrapper.version "$(git -C "$root" log -1 --format=%cs | tr '-' '.')"
wrapper_status="$(git -C "$root" status --porcelain --untracked-files=normal)"
if [[ -n "$wrapper_status" ]]; then
  git -C "$destination" config wrapper.dirty true
else
  git -C "$destination" config wrapper.dirty false
fi

export LC_ALL=C
shopt -s nullglob
upstream_patches=("$upstream_dir"/*.patch)
if (( ${#upstream_patches[@]} == 0 )); then
  echo "No upstream $variant Invidious patches found" >&2
  exit 1
fi
for patch in "${upstream_patches[@]}"; do
  echo "Applying upstream: $(basename "$patch")"
  git -C "$destination" apply "$patch"
done
git -C "$destination" add -f -A
fork_date="$(git -C "$root/invidious" show -s --format=%cI HEAD)"
GIT_AUTHOR_DATE="$fork_date" GIT_COMMITTER_DATE="$fork_date" \
  git -C "$destination" -c maintenance.auto=false -c gc.auto=0 \
  -c commit.gpgsign=false -c user.name="Invidious patch wrapper" \
  -c user.email="invidious-patch@localhost" commit --quiet -m "Apply NerdVPN Invidious patches"
git -C "$destination" -c tag.gpgSign=false tag wrapper-base

local_patches=("$local_dir"/*.patch)
if (( ${#local_patches[@]} )); then
  git -C "$destination" -c maintenance.auto=false -c gc.auto=0 \
    -c commit.gpgsign=false -c user.name="Invidious patch wrapper" \
    -c user.email="invidious-patch@localhost" am --committer-date-is-author-date "${local_patches[@]}"
else
  echo "No local patches to apply."
fi
echo "Prepared checkout: $destination"
