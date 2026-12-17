#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/invidious-variant-test.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT

GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=maintenance.auto GIT_CONFIG_VALUE_0=true \
  GIT_CONFIG_KEY_1=gc.auto GIT_CONFIG_VALUE_1=1 GIT_TRACE="$tmp/git-trace" \
  "$root/scripts/apply-patches.sh" "$tmp/full" >/dev/null
if grep -Eq 'git (maintenance run --auto|gc --auto)' "$tmp/git-trace"; then
  echo "Checkout preparation launched automatic Git maintenance." >&2
  exit 1
fi
"$root/scripts/apply-patches.sh" --lite "$tmp/lite" >/dev/null

node "$root/tests/test-player-range.js" "$tmp/full" "$tmp/lite"

test -f "$tmp/full/src/invidious/views/donate.ecr"
test ! -e "$tmp/lite/src/invidious/views/donate.ecr"
grep -Fq 'https://www.tiekoetter.com/donate' "$tmp/full/src/invidious/views/donate.ecr"
grep -Fq 'https://ko-fi.com/weidenwiesel' "$tmp/full/src/invidious/views/donate.ecr"
for variant in full lite; do
  template="$tmp/$variant/src/invidious/views/template.ecr"
  grep -Fq 'https://forum.tiekoetter.com' "$template"
  grep -Fq 'Contact: tinbox@tiekoetter.com' "$template"
done
grep -Fq 'https://www.tiekoetter.com/donate' "$tmp/lite/src/invidious/views/template.ecr"
grep -Fq 'https://invidious.io/donate/' "$tmp/lite/src/invidious/views/template.ecr"

if "$root/scripts/format-patches.sh" --lite "$tmp/full" >"$tmp/error" 2>&1; then
  echo "Full checkout was accepted for Lite patch export." >&2
  exit 1
fi
grep -Fq 'Checkout is for full, not lite.' "$tmp/error"
if "$root/scripts/format-patches.sh" "$tmp/lite" >"$tmp/error" 2>&1; then
  echo "Lite checkout was accepted for full patch export." >&2
  exit 1
fi
grep -Fq 'Checkout is for lite, not full.' "$tmp/error"

mkdir "$tmp/bin"
cat > "$tmp/bin/docker" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$2" == "-f" && "$3" == "-" ]]; then
  grep -Fq 'FROM 84codes/crystal:${CRYSTAL_VERSION:-latest}-alpine' /dev/stdin
else
  [[ "$2" == "--build-arg" && "$3" == "release=$TEST_RELEASE" ]]
  [[ " $* " == *" -t $TEST_IMAGE "* ]]
  source_dir="${@: -1}"
  if [[ "$TEST_VARIANT" == lite ]]; then
    test ! -e "$source_dir/src/invidious/views/donate.ecr"
    grep -Fq 'https://www.tiekoetter.com/donate' "$source_dir/src/invidious/views/template.ecr"
  else
    grep -Fq 'https://www.tiekoetter.com/donate' "$source_dir/src/invidious/views/donate.ecr"
  fi
fi
EOF
chmod +x "$tmp/bin/docker"
PATH="$tmp/bin:$PATH" TEST_VARIANT=full TEST_RELEASE=1 TEST_IMAGE=invidious-patch:local \
  "$root/scripts/build-container-image.sh" >/dev/null
PATH="$tmp/bin:$PATH" TEST_VARIANT=lite TEST_RELEASE=1 TEST_IMAGE=invidious-patch-lite:local \
  "$root/scripts/build-container-image.sh" --lite >/dev/null
PATH="$tmp/bin:$PATH" TEST_VARIANT=lite TEST_RELEASE=0 TEST_IMAGE=example:dev \
  "$root/scripts/build-container-image.sh" --lite example:dev development >/dev/null
echo "Full and Lite patch and build selection checks passed."
