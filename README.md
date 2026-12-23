# invidious-patch

This is the build wrapper for my Invidious instance,
**[invidious.tiekoetter.com](https://invidious.tiekoetter.com)**.

It does not contain Invidious itself. It takes a pinned revision of the
[NerdVPN Invidious fork](https://git.nerdvpn.de/NerdVPN.de/invidious), applies
my patches on top, and builds a container image from the result. The approach is
inspired by my
[invidious-companion-patch](https://github.com/tiekoetter/invidious-companion-patch).

**Having trouble with the instance?** Open an
[issue](https://github.com/tiekoetter/invidious-patch/issues), ask in the
[forum](https://forum.tiekoetter.com), or email
[invidious@tiekoetter.com](mailto:invidious@tiekoetter.com).

> [!WARNING]
> The images are built for my instance and are not a drop-in replacement for
> upstream Invidious. If you want to run them yourself, read
> [Running it yourself](#running-it-yourself) first.

## What is different

These changes are added on top of the NerdVPN fork:

- **Playback:** Playback and downloads use the selected Companion. DASH `Range`
  headers are preserved for Companion and ytproxy playback.
- **Content-security policy:** Companion URLs with a path prefix work, and the
  policy is ready before the first backend health check.
- **Embeds:** Video embeds are disabled. Embed URLs are not served, and watch
  pages cannot be framed.
- **Error messages:** Playback errors link to this repository's issues, the
  forum and the instance's email address.
- **Links:** A forum link and a Tiekoetter.com donation link are added, along
  with a hidden spam-trap address.
- **Version:** The displayed version and software metadata point to the commit
  in this repository that the image was built from.

## Full and Lite

There are two variants, each with its own set of patches:

| | Full | Lite |
| --- | --- | --- |
| Database | PostgreSQL | Redis only, no PostgreSQL |
| Accounts, subscriptions, popular feed, API access keys | Yes | Removed |
| Tiekoetter.com donation link | On the fork's donation page | In the footer |
| Prebuilt image | None, build it manually | `ghcr.io/tiekoetter/invidious-patch-lite` |

The Lite footer also keeps the Invidious.io link and links to NerdVPN.de's
donation page.

## Running it yourself

### Prebuilt image

Only Lite is published automatically:

```sh
docker pull ghcr.io/tiekoetter/invidious-patch-lite:latest
```

### Build locally

You need Git, Bash and Docker with BuildKit.

1. Clone the repository and initialize the two required submodules:

   ```sh
   git clone https://github.com/tiekoetter/invidious-patch.git
   cd invidious-patch
   git submodule update --init invidious
   git -C invidious submodule update --init build
   ```

2. Build the variant you want:

   ```sh
   # Full
   ./scripts/build-container-image.sh invidious-patch:local release

   # Lite
   ./scripts/build-container-image.sh --lite invidious-patch-lite:local release
   ```

   Replace `release` with `development` for a development build.

The build also runs the application's Crystal specs. It works in a temporary
checkout that is always removed afterwards, so your source checkouts are not
modified.

### Configuration

See the [fork's README](https://git.nerdvpn.de/NerdVPN.de/invidious) for runtime
configuration, database migrations, dependencies and compatibility warnings.

**Switching from Full to Lite:** Back up PostgreSQL and keep the original image
before you switch, and follow the fork's Lite deployment guide
(`invidious/patches/invidious-lite/README.md`, available once the submodules are
initialized). Disabling registration on a Full instance does not disable
existing accounts.

**Dracula theme:** The fork's themes need no patch. To make Dracula the default,
add this to the Invidious configuration:

```yaml
default_user_preferences:
  theme_light: "dracula_light"
  theme_dark: "dracula_dark"
```

Existing user preferences are not overridden.

---

The rest of this document is for maintaining the wrapper.

## How it works

The `invidious` submodule pins the NerdVPN fork. The fork in turn pins the
Invidious application as its own `build` submodule and ships its own patches.
The wrapper applies the fork's patches first, then the local ones, each in
filename order:

| Variant | 1. Fork patches | 2. Local patches |
| --- | --- | --- |
| Full | `invidious/patches/invidious` | `patches/*.patch` |
| Lite | `invidious/patches/invidious-lite` | `patches-lite/*.patch` |

The build script then builds the fork's `nerdvpn/crystal-oci:latest` builder
image, followed by the application image. The builder pulls its Crystal base
directly from Docker Hub and keeps the Crystal and OpenSSL versions specified by
the pinned fork.

Builds from a wrapper checkout with uncommitted changes are marked as modified.
If you build from an unpublished commit, the version shown will not be available
on GitHub.

## Changing patches

The two patch series are independent, and each patch must apply to its own
variant. The commands below are for Full. For Lite, pass `--lite` to both
scripts and use `.work/invidious-lite` and `patches-lite/` instead.

1. Prepare a patched checkout:

   ```sh
   ./scripts/apply-patches.sh
   cd .work/invidious
   ```

2. Edit the files and commit each logical change separately:

   ```sh
   git add <files>
   git commit -m "Describe the change"
   cd ../..
   ```

3. Move the old patch files out of the way, then export. Export writes one file
   per local commit, including the existing patches, and refuses to run while
   old patch files are present:

   ```sh
   mkdir -p .work/old-patches
   mv patches/*.patch .work/old-patches/
   ./scripts/format-patches.sh
   ```

4. Review and commit the resulting patch files in this repository.

Good to know:

- The `wrapper-base` tag in the prepared checkout marks the point after the
  fork's patches. Local patch commits follow it.
- Uncommitted changes and merge commits cannot be exported.
- An existing prepared checkout is never replaced. Save your work and remove it
  before preparing again.
- If a patch fails to apply, the checkout is kept for inspection. Use
  `git am --abort` there to stop a failed local patch application.
- Both scripts accept a different checkout path as the last argument, after any
  `--lite` flag.

### Tests

Neither test needs Docker, and both cover both variants:

| Command | Requires | Checks |
| --- | --- | --- |
| `./tests/test-variants.sh` | Node.js | Patch replay, DASH `Range` headers, Companion selection, disabled embeds and build selection |
| `./tests/test-csp-startup.sh` | Crystal | Startup content-security policy and selected Companion |

## Updating the fork

A scheduled GitHub workflow checks for new fork revisions and opens a pull
request listing the new commits, changed files and submodule revisions. Its
checks wait for manual approval because the pull request is opened by a
workflow.

To update manually, remove any existing prepared checkouts, then run:

```sh
git submodule update --remote invidious
git -C invidious submodule update --init build
./scripts/apply-patches.sh
./scripts/apply-patches.sh --lite
```

Test or build both variants, then commit the changed `invidious` submodule
pointer. If patches fail to apply, fix and export them before accepting the
update.

To pin a specific release or commit, check it out in `invidious` instead of
running the first command, then continue with the remaining steps.

## GitHub Actions

Pushes to `main` and version tags build and publish the Lite image. Pull
requests are built without publishing. The repository's Actions settings must
allow workflows to create pull requests.

### Source mirror

GitHub Actions fetches the fork through a read-only SSH mirror on
`luna.sys.tiekoetter.net:27`. The mirror refreshes from NerdVPN on each
connection, and the fetch fails if that refresh fails. The application submodule
still comes directly from GitHub, and local clones use the URL in `.gitmodules`.

**Repository setup:** Set the Actions secret `INVIDIOUS_MIRROR_SSH_KEY` to the
private key authorized for the mirror. The SSH host key is pinned in
`scripts/fetch-ci-source.sh`; if the server key changes, verify and update it.
Pull requests from forks cannot access the secret, so those changes must be
built from a trusted branch or a maintainer-run workflow.

**Server setup:** The mirror account needs:

- Git and `flock`
- a bare mirror at `~/invidious.git`, created with `git clone --mirror` from the
  URL in `.gitmodules`
- an authorized key that uses the `restrict` option and a forced command
  pointing to the installed `scripts/serve-invidious-mirror.sh`

## License

This repository, including the build scripts and patches, is licensed under the
[GNU Affero General Public License v3.0 only](./LICENSE) (`AGPL-3.0-only`), the
same license as [Invidious](https://github.com/iv-org/invidious).

The NerdVPN fork and Invidious are included as submodules and remain the
copyright of their respective authors.
