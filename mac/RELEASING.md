# Distributing Time Pocket for Mac

The Mac package contains the native app, its MIT license and a shortcut to Applications. No mobile sources, npm packages or personal records are required. Packaging runs in a fresh directory and leaves an existing local app in place.

## Choose a channel

| Channel | Tag example | Source | Distribution |
| --- | --- | --- | --- |
| Private test | `mac-v1.2.0-preview.2` | A commit in `dev` | Ad hoc signature, GitHub prerelease, no Apple notarization |
| Stable | `mac-v1.2.0` | A commit in `main` | Developer ID signature, Apple's notarization ticket and a regular GitHub Release |

The three version numbers must match `CFBundleShortVersionString` in [Info.plist](Resources/Info.plist). Use a fresh positive preview number for each new test build. An existing release tag stays attached to its original commit.

The preview uses the normal app identifier and local database. Quit other copies before opening it. Back up existing data before testing. See [backup compatibility](README.md#protect-your-records). A preview can be blocked by macOS on another Mac. In that case, build locally from the tagged source or wait for a notarized build.

## Test the installer on dev

To verify the Finder installer layout on GitHub Actions without publishing a tag, trigger the [installer workflow](../.github/workflows/mac-installer.yml) manually (`workflow_dispatch`). It builds an ad hoc candidate using the next preview number, mounts it and verifies the Finder settings, app signature, icon, license and Applications shortcut. Download the DMG and checksum from the run's **Artifacts** for seven days. The job creates no tag or release and never uses signing credentials. Anyone with access to the public workflow can download its artifacts.

The Finder window uses a static 1×/2× TIFF with a directional trail. Only the two native icons are visible. The [animated drag guide](README.md#from-the-app-to-applications) uses the same positions in `script/dmg/layout.json`. To regenerate it from `mac/`, run the following on a Mac.

```sh
mkdir -p .cache/installer
swift script/dmg/artwork.swift .cache/installer --guide
cp .cache/installer/mac-install.gif ../docs/images/mac-install.gif
```

## Build a local preview

From `mac/` on Apple Silicon with Xcode developer tools and Python 3.9+, run these commands. Setup installs pinned packaging tools in a local virtual environment. Run it again after dependency changes.

```sh
./script/dmg/setup.sh
swift test
./script/package_dmg.sh mac-v1.2.0-preview.3
./script/verify_dmg.sh mac-v1.2.0-preview.3
```

The packaging script creates a compressed read-only disk image and a matching `.sha256` file in `mac/dist/`. It checks the bundle, architecture and compressed image. The verification script needs a Mac that can mount disk images. It mounts read-only, checks the shortcut, executable, version, resources and signature, then detaches the image.

To check a downloaded pair in the same directory, run `shasum -a 256 -c TimePocket-1.2.0-preview.3-arm64.dmg.sha256`. Open the DMG and drag **Time Pocket** to **Applications**. Launch from Applications and look for the flame in the menu bar.

## Publish a private preview

Push a preview tag from `dev`, then trigger the [Mac release workflow](../.github/workflows/mac-release.yml) manually (`workflow_dispatch`) with `tag` set to that preview tag. Check the version and choose an unused tag. From the repository root, after the workflow and app changes are in `dev`, run the following with the desired preview number.

```sh
git switch dev
git pull --ff-only origin dev
tag=mac-v1.2.0-preview.3
git tag -a "$tag" -m "Time Pocket for Mac 1.2.0 preview 3"
git push origin "refs/tags/$tag"
gh workflow run mac-release.yml -f tag="$tag"
```

The job checks the channel and commit, runs the Mac tests, builds and verifies the image, then attaches the DMG and checksum to a [GitHub Release](https://github.com/lch5518/TimePocket/releases). Preview jobs only publish while the repository is private and never mark the release as latest. A prerelease label alone does not restrict access. Review preview assets before any future repository visibility change.

## Prepare a stable release

A stable release requires a **Developer ID Application** certificate and its corresponding private key, plus notary service credentials. Never put secrets in the repository, issues, logs or chat.

### Local one-command release (recommended)

Because GitHub-hosted `macos-26` arm64 runners frequently hit capacity queue timeouts, stable releases default to running locally on Apple Silicon via [release_local.sh](script/release_local.sh):

1. Import your **Developer ID Application** certificate into your Mac keychain (`security find-identity -v -p codesigning`).
2. Store notary credentials once with `xcrun notarytool store-credentials TimePocket`.
3. Authenticate `gh` with the repository owner account.
4. After bumping the version and committing on `dev`, run from `mac/`:

```sh
# Validate git state, version, Developer ID, notary profile, and gh auth first:
./script/release_local.sh --promote --dry-run

# Promote dev -> main, push tag mac-vX.Y.Z, run tests, build, sign, notarize, verify, and publish:
./script/release_local.sh --promote --notes-file /path/to/release-notes.md
```

If `main` and the `mac-vX.Y.Z` tag are already pushed, omit `--promote`. Pass `--no-publish` to build, sign, notarize, and verify `mac/dist/TimePocket-X.Y.Z-arm64.dmg` locally without creating a GitHub Release.

### Manual GitHub Actions fallback (`workflow_dispatch`)

For cloud builds on GitHub Actions, configure these Actions secrets for the repository before manually running the workflow:

| Secret | Value |
| --- | --- |
| `MAC_CERTIFICATE_P12_BASE64` | Base64 encoding of a password-protected Developer ID Application PKCS#12 export containing the private key |
| `MAC_CERTIFICATE_PASSWORD` | Password for that export |
| `APPLE_ID` | Apple Account used for notarization |
| `APPLE_TEAM_ID` | Developer team matching the signing identity |
| `APPLE_APP_SPECIFIC_PASSWORD` | App-specific password for the notary service |

The signing job uses a temporary keychain on a GitHub-hosted runner. It signs the app with the hardened runtime and timestamp, signs the DMG, submits the DMG to Apple and checks for acceptance. It staples and verifies the ticket and assesses the downloaded format before publishing. Missing credentials or failed checks stop the release. There is no fallback to ad hoc signing for stable tags.

After promoting the tested source to `main` and pushing the `mac-vX.Y.Z` tag, trigger the [Mac release workflow](https://github.com/lch5518/TimePocket/actions/workflows/mac-release.yml) manually (`gh workflow run mac-release.yml -f tag=mac-vX.Y.Z`), download both assets and verify on a second Mac. Point the README download link at the verified release.

See [Apple's Mac distribution guide](https://developer.apple.com/documentation/xcode/packaging-mac-software-for-distribution) and [GitHub's certificate setup guide](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications).
