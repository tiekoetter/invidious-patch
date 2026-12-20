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
          TestCompanion.new(URI.parse("https://example.org/companion")),
        ]
      end
      CONFIG = TestConfig.new

      class TestContext
        def initialize(@index : Int32)
        end

        def get(key : String)
          raise "Unexpected context key #{key}" unless key == "current_companion"
          @index
        end
      end

      require "./src/invidious/helpers/utils"
      require "./src/invidious/helpers/backend_info"

      expected = [
        " https://example.com/companion/",
        " https://example.net:8282/",
        " https://example.org/companion/",
      ]
      expected.each_with_index do |source, index|
        actual = BackendInfo.get_csp(index)
        raise "Unexpected startup CSP: #{actual}" unless actual == {source, source}
        companion = BackendInfo.current_companion(TestContext.new(index))
        raise "Selected backend does not match CSP" unless " #{companion_csp_source(companion.public_url.to_s)}" == source
      end
    '

    crystal eval '
      require "uri"
      require "json"
      require "html"

      class Config
        record CompanionConfig, public_url : URI
        getter dmca_content = [] of String

        def disabled?(feature : String)
          false
        end
      end
      CONFIG = Config.new

      class Video
        getter id = "test-video"
        getter title = "Test video"
      end

      module I18n
        def self.translate(locale, key, *args)
          key
        end
      end

      module Invidious::Videos::Captions
        record Metadata, name : String, language_code : String
      end
      module Invidious::Videos::Formats
        def self.itag_to_metadata?(itag) : Hash(String, JSON::Any)?
          nil
        end
      end
      def invidious_companion_encrypt(id)
        "test-token"
      end

      require "./src/invidious/frontend/watch_page"

      fmt = JSON.parse(%({"mimeType":"video/mp4","itag":18})).as_h
      assets = Invidious::Frontend::WatchPage::VideoAssets.new(
        [fmt], [] of Hash(String, JSON::Any), [] of Hash(String, JSON::Any),
        [] of Invidious::Videos::Captions::Metadata
      )
      video = Video.new
      ["a", "b", "c"].each do |host|
        companion = Config::CompanionConfig.new(URI.parse("https://#{host}.example.com/companion"))
        html = Invidious::Frontend::WatchPage.download_widget("en-US", video, assets, companion)
        raise "Download URL does not match selected backend: #{html}" unless html.includes?("action=\u0027https://#{host}.example.com/companion/download?check=test-token\u0027")
      end
      html = Invidious::Frontend::WatchPage.download_widget("en-US", video, assets, nil)
      raise "Local download URL changed: #{html}" unless html.includes?("action=\u0027/download\u0027")
    '
  )
done

echo "Companion selection, download URLs and startup CSP passed for both variants."
