# Invidious patch wrapper

Builds the [NerdVPN Invidious fork](https://git.nerdvpn.de/NerdVPN.de/invidious)
at a pinned revision, with an optional local patch series. Inspired by
[invidious-companion-patch](https://github.com/tiekoetter/invidious-companion-patch).
The pinned fork itself contains the Invidious application as a second submodule
and its own patches. This wrapper applies **all** of the fork's `patches/invidious`
series first, including its instance-specific patches, then applies this
repository's `patches/*.patch` in filename order. The local patch adds a forum
link, a hidden spam-trap address, and a Tiekoetter.com donation link alongside
the fork's existing donation options. This builds the normal fork, not its
separate Lite variant.

## Setup and build

Requires Git, Bash and Docker with BuildKit. Clone and initialize the two
required submodules:

```sh
git clone <this-repository-url>
cd invidious-patch
git submodule update --init invidious
git -C invidious submodule update --init build
```

Build a local release image (the optional second argument is `development`):

```sh
./scripts/build-container-image.sh invidious-patch:local release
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
alternative checkout path as their first argument.

## Updating versions

The `invidious` submodule pins the fork revision; that revision pins the
application revision and its corresponding upstream patch series. To try the
latest fork revision:

```sh
git submodule update --remote invidious
git -C invidious submodule update --init build
./scripts/apply-patches.sh
# Test or build, then commit the changed invidious submodule pointer.
```

Use a fresh preparation checkout as described above. To pin a specific fork
release or commit instead, check it out in `invidious`, update its `build`
submodule as above, and commit the outer submodule pointer. If patches fail,
resolve and refresh them before accepting the version update. The scheduled
GitHub workflow proposes updates in a pull request and reports patch failures.
The repository's GitHub Actions settings must allow workflows to create pull
requests. The build workflow publishes successful default-branch and version-tag
builds to GHCR; pull requests are built without publishing.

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
