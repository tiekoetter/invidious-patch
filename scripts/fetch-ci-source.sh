#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-pinned}"
if (( $# > 1 )) || [[ "$mode" != pinned && "$mode" != latest ]]; then
  echo "Usage: $0 [pinned|latest]" >&2
  exit 1
fi
if [[ -z "${MIRROR_SSH_KEY:-}" ]]; then
  echo "INVIDIOUS_MIRROR_SSH_KEY is required to fetch the fork through the mirror." >&2
  echo "GitHub does not provide repository secrets to workflows from fork pull requests." >&2
  exit 1
fi

tmp="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/invidious-mirror.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
umask 077
printf '%s\n' "$MIRROR_SSH_KEY" > "$tmp/key"
unset MIRROR_SSH_KEY
printf '%s\n' '[luna.sys.tiekoetter.net]:27 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMUlS3r2J0xLe2Yc34goeZhWhOb+Kpn1id4I0tqMnLLI' > "$tmp/known_hosts"

export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$tmp/known_hosts -i $tmp/key"
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="url.ssh://invidious-mirror@luna.sys.tiekoetter.net:27/invidious.git.insteadOf"
export GIT_CONFIG_VALUE_0="https://git.nerdvpn.de/NerdVPN.de/invidious"

if [[ "$mode" == latest ]]; then
  git -C "$root" submodule update --init --remote invidious
else
  git -C "$root" submodule update --init invidious
fi
git -C "$root/invidious" submodule update --init build
