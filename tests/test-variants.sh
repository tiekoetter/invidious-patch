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
node "$root/tests/test-playback-and-embeds.js" "$tmp/full" "$tmp/lite"

expected_commit="$(git -C "$root" rev-parse --verify HEAD)"
expected_version="$(git -C "$root" log -1 --format=%cs | tr '-' '.')"
expected_dirty=false
wrapper_status="$(git -C "$root" status --porcelain --untracked-files=normal)"
if [[ -n "$wrapper_status" ]]; then
  expected_dirty=true
fi

test -f "$tmp/full/src/invidious/views/donate.ecr"
test ! -e "$tmp/lite/src/invidious/views/donate.ecr"
grep -Fq 'https://www.tiekoetter.com/donate' "$tmp/full/src/invidious/views/donate.ecr"
grep -Fq 'https://ko-fi.com/weidenwiesel' "$tmp/full/src/invidious/views/donate.ecr"
for variant in full lite; do
  template="$tmp/$variant/src/invidious/views/template.ecr"
  grep -Fq 'https://forum.tiekoetter.com' "$template"
  grep -Fq 'Contact: tinbox@tiekoetter.com' "$template"
  grep -Fq 'https://github.com/tiekoetter/invidious-patch/commit/<%= WRAPPER_COMMIT %>' "$template"
  grep -Fq '<% if WRAPPER_DIRTY == "true" %> (modified)<% end %>' "$template"
  [[ "$(git -C "$tmp/$variant" config --get wrapper.commit)" == "$expected_commit" ]]
  [[ "$(git -C "$tmp/$variant" config --get wrapper.version)" == "$expected_version" ]]
  [[ "$(git -C "$tmp/$variant" config --get wrapper.dirty)" == "$expected_dirty" ]]
  grep -Fq 'git config --get wrapper.commit' "$tmp/$variant/src/invidious.cr"
  grep -Fq 'git config --get wrapper.version' "$tmp/$variant/src/invidious.cr"
  grep -Fq 'git config --get wrapper.dirty' "$tmp/$variant/src/invidious.cr"
  errors="$tmp/$variant/src/invidious/helpers/errors.cr"
  grep -Fq "href='https://github.com/tiekoetter/invidious-patch/issues'" "$errors"
  grep -Fq "href='https://forum.tiekoetter.com'" "$errors"
  grep -Fq "href='mailto:invidious@tiekoetter.com'" "$errors"
  if grep -Eq 'https://nerdvpn\.de/contact|https://git\.nerdvpn\.de/NerdVPN\.de/invidious/issues' "$errors"; then
    echo "Unexpected NerdVPN playback error reporting link in $variant." >&2
    exit 1
  fi
done
grep -Fq 'https://www.tiekoetter.com/donate' "$tmp/lite/src/invidious/views/template.ecr"
grep -Fq 'https://invidious.io/donate/' "$tmp/lite/src/invidious/views/template.ecr"
grep -Fq 'https://nerdvpn.de/donate' "$tmp/lite/src/invidious/views/template.ecr"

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
  [[ "$(git -C "$source_dir" config --get wrapper.commit)" == "$TEST_COMMIT" ]]
  [[ "$(git -C "$source_dir" config --get wrapper.version)" == "$TEST_VERSION" ]]
  [[ "$(git -C "$source_dir" config --get wrapper.dirty)" == "$TEST_DIRTY" ]]
  if [[ "$TEST_VARIANT" == lite ]]; then
    test ! -e "$source_dir/src/invidious/views/donate.ecr"
    grep -Fq 'https://www.tiekoetter.com/donate' "$source_dir/src/invidious/views/template.ecr"
  else
    grep -Fq 'https://www.tiekoetter.com/donate' "$source_dir/src/invidious/views/donate.ecr"
  fi
fi
EOF
chmod +x "$tmp/bin/docker"
export TEST_COMMIT="$expected_commit" TEST_VERSION="$expected_version" TEST_DIRTY="$expected_dirty"
PATH="$tmp/bin:$PATH" TEST_VARIANT=full TEST_RELEASE=1 TEST_IMAGE=invidious-patch:local \
  "$root/scripts/build-container-image.sh" >/dev/null
PATH="$tmp/bin:$PATH" TEST_VARIANT=lite TEST_RELEASE=1 TEST_IMAGE=invidious-patch-lite:local \
  "$root/scripts/build-container-image.sh" --lite >/dev/null
PATH="$tmp/bin:$PATH" TEST_VARIANT=lite TEST_RELEASE=0 TEST_IMAGE=example:dev \
  "$root/scripts/build-container-image.sh" --lite example:dev development >/dev/null
echo "Full and Lite patch and build selection checks passed."
