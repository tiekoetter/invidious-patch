# Invidious patch wrapper

Builds the full and Lite variants of the
[NerdVPN Invidious fork](https://git.nerdvpn.de/NerdVPN.de/invidious)
at a pinned revision, with separate local patch series. Inspired by
[invidious-companion-patch](https://github.com/tiekoetter/invidious-companion-patch).
The pinned fork contains the Invidious application as a second submodule and
its own patches. The wrapper applies the appropriate upstream series, followed
by the local series, in filename order:

| Variant | Upstream series | Local series |
| --- | --- | --- |
| Full | `invidious/patches/invidious` | `patches/*.patch` |
| Lite | `invidious/patches/invidious-lite` | `patches-lite/*.patch` |

Both variants include the forum link and hidden spam-trap address. Full adds a
Tiekoetter.com link to the fork's donation page; Lite adds it to the footer,
alongside the existing Invidious.io link and NerdVPN.de's donation page.
Both also fix the Companion content-security policy for URLs with a path prefix
and initialize it before the first backend health check. Playback and downloads
use the selected Companion, matching the page's policy. Video embeds are
disabled; watch pages cannot be framed and embed URLs are not served. They
preserve DASH Range headers for Companion and ytproxy playback.
Playback errors point to this wrapper's GitHub issues, the Tiekoetter forum,
and the instance's email address.
The displayed version and software metadata identify the wrapper commit rather
than the temporary patched checkout. Builds from a modified wrapper checkout
are marked as modified; unpublished commits will not be available on GitHub.

The fork's existing themes can be configured without a patch. For Dracula
defaults, set the following under `default_user_preferences` in the Invidious
configuration:

```yaml
default_user_preferences:
  theme_light: "dracula_light"
  theme_dark: "dracula_dark"
```

These settings do not override existing user preferences. The Dracula themes
use their own accent colors, not `#aa99cb`.

Lite uses Redis without PostgreSQL. It removes accounts, subscriptions, the
popular feed, API access keys and the fork's donation page. Disabling
registration on a full instance does not disable existing accounts. Back up
PostgreSQL and retain the original image before switching; see the fork's
[Lite deployment guide](./invidious/patches/invidious-lite/README.md).

## Setup and build

Requires Git, Bash and Docker with BuildKit. Clone and initialize the two
required submodules:

```sh
git clone <this-repository-url>
cd invidious-patch
git submodule update --init invidious
git -C invidious submodule update --init build
```

Build a local release image (the optional final argument is `development`):

```sh
./scripts/build-container-image.sh invidious-patch:local release
./scripts/build-container-image.sh --lite invidious-patch-lite:local release
```

Each build prepares a fresh temporary checkout, builds the fork's required
`nerdvpn/crystal-oci:latest` builder image, and builds the application image.
The builder pulls its Crystal base directly from Docker Hub, preserving the
Crystal and OpenSSL versions specified by the pinned fork.
The temporary checkout is removed even on failure. The original source
checkouts are not modified. The image build runs the application's Crystal
specs through its Dockerfile. See the fork's README for its runtime
configuration, database migrations, dependencies, and compatibility warnings;
this is not a drop-in replacement for upstream Invidious.

## Adding patches

```sh
./scripts/apply-patches.sh
cd .work/invidious
# Edit files, then commit each logical change with git.
git add <files>
git commit -m "Describe the change"
cd ../..
./scripts/format-patches.sh
```

The prepared checkout contains a `wrapper-base` tag after the fork's patches,
followed by any existing local patch commits. Export creates one
`git format-patch` file per local commit. To refresh existing patches, first
move the old `patches/*.patch` files elsewhere; export deliberately refuses to
overwrite them. Review and commit the resulting patch files in this repository.
Uncommitted changes and merge commits cannot be exported. A failed patch application leaves the
prepared checkout in place for inspection (`git am --abort` can stop a failed
local patch application).

Preparation refuses to replace an existing `.work/invidious` checkout. Remove
it only after saving any work, then prepare again. Both scripts accept an
alternative checkout path after any `--lite` flag. For Lite, use
`./scripts/apply-patches.sh --lite` and
`./scripts/format-patches.sh --lite`; the checkout is
`.work/invidious-lite` and patches are exported to `patches-lite/`.
The two series are independent, and each patch must apply to its own variant.
Run `./tests/test-variants.sh` with Node.js to check patch replay, DASH Range
headers, companion selection, disabled embeds and build selection for both
variants without Docker. Run `./tests/test-csp-startup.sh` with Crystal
installed to test the startup policy and selected companion for both variants.

## Updating versions

The `invidious` submodule pins the fork revision; that revision pins the
application revision and its corresponding upstream patch series. To try the
latest fork revision:

```sh
git submodule update --remote invidious
git -C invidious submodule update --init build
./scripts/apply-patches.sh
./scripts/apply-patches.sh --lite
# Test or build both variants, then commit the changed invidious submodule pointer.
```

Use a fresh preparation checkout as described above. To pin a specific fork
release or commit instead, check it out in `invidious`, update its `build`
submodule as above, and commit the outer submodule pointer. If patches fail,
resolve and refresh them before accepting the version update. The scheduled
GitHub workflow checks the submodule diff and proposes updates in a pull
request that lists the fork's new commits, changed files and submodule
revisions. Patch checks and the Lite image build run from the pull-request
workflow; GitHub holds that run for approval because the pull request is
opened by the workflow.
The repository's GitHub Actions settings must allow workflows to create pull
requests. Automated workflows currently build and publish only Lite to
`ghcr.io/tiekoetter/invidious-patch-lite`; Full remains available for manual
builds. Pull requests are built without publishing.

## GitHub Actions source mirror

GitHub Actions fetches the fork through a read-only SSH mirror on
`luna.sys.tiekoetter.net:27`; local clones continue to use the URL in
`.gitmodules`. The mirror refreshes from NerdVPN on each connection, and fails
the fetch if the refresh fails. The application submodule still comes directly
from GitHub.

Set the repository Actions secret `INVIDIOUS_MIRROR_SSH_KEY` to the private
key authorized for the mirror. The SSH host key is pinned in
`scripts/fetch-ci-source.sh`; verify and update it if the server key changes.
Repository secrets are not available to pull requests from forks, so those
builds require a trusted branch or maintainer-run workflow instead.

On the server, `scripts/serve-invidious-mirror.sh` is the forced command for
the mirror key. Its account must have Git, `flock`, and a bare mirror at
`~/invidious.git` created with `git clone --mirror` from the URL in
`.gitmodules`. The key must use the `restrict` authorized-keys option and a
forced command pointing to the installed script.
