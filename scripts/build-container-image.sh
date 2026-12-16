#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
image="${1:-invidious-patch:local}"
mode="${2:-release}"
case "$mode" in
  release) release=1 ;;
  development) release=0 ;;
  *) echo "Usage: $0 [image:tag] [release|development]" >&2; exit 1 ;;
esac
if (( $# > 2 )); then
  echo "Usage: $0 [image:tag] [release|development]" >&2
  exit 1
fi
if ! command -v docker >/dev/null; then
  echo "Docker is required to build the image." >&2
  exit 1
fi
tmp="$(mktemp -d "${TMPDIR:-/tmp}/invidious-patch.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT

"$root/scripts/apply-patches.sh" "$tmp/invidious"
sed 's|^FROM mirror\.gcr\.io/84codes/crystal:|FROM 84codes/crystal:|' \
  "$root/invidious/crystal-oci/Dockerfile" > "$tmp/crystal.Dockerfile"
if ! grep -Eq '^FROM (docker\.io/)?84codes/crystal:' "$tmp/crystal.Dockerfile"; then
  echo "Crystal builder Dockerfile does not contain the expected base image." >&2
  exit 1
fi
docker build -f - -t nerdvpn/crystal-oci:latest "$root/invidious/crystal-oci" < "$tmp/crystal.Dockerfile"
docker build --build-arg "release=$release" -f "$tmp/invidious/docker/Dockerfile" -t "$image" "$tmp/invidious"
