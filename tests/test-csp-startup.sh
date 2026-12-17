#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/invidious-csp-test.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT

for variant in full lite; do
  if [[ "$variant" == lite ]]; then
    "$root/scripts/apply-patches.sh" --lite "$tmp/$variant" >/dev/null
  else
    "$root/scripts/apply-patches.sh" "$tmp/$variant" >/dev/null
  fi

  (
    cd "$tmp/$variant"
    crystal eval '
      require "uri"
      require "json"

      record TestCompanion, public_url : URI
      class TestConfig
        getter invidious_companion = [
          TestCompanion.new(URI.parse("https://example.com/companion")),
          TestCompanion.new(URI.parse("https://example.net:8282")),
        ]
      end
      CONFIG = TestConfig.new

      require "./src/invidious/helpers/utils"
      require "./src/invidious/helpers/backend_info"

      expected = [
        " https://example.com/companion/",
        " https://example.net:8282/",
      ]
      expected.each_with_index do |source, index|
        actual = BackendInfo.get_csp(index)
        raise "Unexpected startup CSP: #{actual}" unless actual == {source, source}
      end
    '
  )
done

echo "Companion CSP is initialized before health checks for both variants."
