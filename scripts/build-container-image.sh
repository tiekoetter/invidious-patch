#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
variant=full
if [[ "${1:-}" == "--lite" ]]; then
  variant=lite
  shift
fi
if [[ "$variant" == lite ]]; then
  default_image=invidious-patch-lite:local
else
  default_image=invidious-patch:local
fi
image="${1:-$default_image}"
mode="${2:-release}"
case "$mode" in
  release) release=1 ;;
  development) release=0 ;;
  *) echo "Usage: $0 [--lite] [image:tag] [release|development]" >&2; exit 1 ;;
esac
if (( $# > 2 )); then
  echo "Usage: $0 [--lite] [image:tag] [release|development]" >&2
  exit 1
fi
if ! command -v docker >/dev/null; then
  echo "Docker is required to build the image." >&2
  exit 1
fi
tmp="$(mktemp -d "${TMPDIR:-/tmp}/invidious-patch.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT

if [[ "$variant" == lite ]]; then
  "$root/scripts/apply-patches.sh" --lite "$tmp/invidious"
else
  "$root/scripts/apply-patches.sh" "$tmp/invidious"
fi
sed 's|^FROM mirror\.gcr\.io/84codes/crystal:|FROM 84codes/crystal:|' \
  "$root/invidious/crystal-oci/Dockerfile" > "$tmp/crystal.Dockerfile"
if ! grep -Eq '^FROM (docker\.io/)?84codes/crystal:' "$tmp/crystal.Dockerfile"; then
  echo "Crystal builder Dockerfile does not contain the expected base image." >&2
  exit 1
fi
docker build -f - -t nerdvpn/crystal-oci:latest "$root/invidious/crystal-oci" < "$tmp/crystal.Dockerfile"
docker build --build-arg "release=$release" -f "$tmp/invidious/docker/Dockerfile" -t "$image" "$tmp/invidious"
