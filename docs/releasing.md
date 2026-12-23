# Releasing

[`Release`](../.github/workflows/release.yml) publishes the version in `macos/VERSION`. Bump that file on `main`, add a `## <version> - <date>` section to [`CHANGELOG.md`](../CHANGELOG.md), which becomes the release notes, push, then start the workflow from the Actions tab or with:

```sh
gh workflow run release.yml --repo richard-better/menagerie
```

It runs on GitHub's `xcode-27` runner (macOS 27, Xcode 27.2). It refuses a version that already has a release, runs the Swift tests and lint, imports the Developer ID certificate into a keychain of its own, and runs `scripts/bundle --release`. That signs the app, notarizes it with the App Store Connect API key, staples the ticket, and writes `Menagerie-<version>.zip` and `SHA256SUMS`. The workflow publishes them as the GitHub release `v<version>`, marked latest, with the changelog's section for that version as its notes; it refuses a version the changelog has no section for. It then starts [`richard-better/homebrew-tap`](https://github.com/richard-better/homebrew-tap)'s update workflow for the `menagerie` cask, which checks the ZIP against `SHA256SUMS` and moves the cask on. The tap also runs that update every day, so without `HOMEBREW_TAP_TOKEN` the cask follows within a day.

The app has no updater of its own: Homebrew updates it with `brew upgrade --cask menagerie`.

## Experimental Mesh preview

Standard builds omit the simulated Mesh graph, exit controls and country flags. For a local preview, run `MENAGERIE_MESH=1 scripts/bundle`. Run `MENAGERIE_MESH=1 swift test --package-path macos` to include the Mesh tests. The flag is read at build time.

## Screenshots

`docs/screenshots` holds the README's and the site's screenshots, each a whole window or the whole popover. Retake them for a release that changes what they show: build with `scripts/bundle`, run `scripts/gallery` (or `scripts/gallery --show-popover`), which opens a separate copy of the app on a made-up fleet, and capture each window with `screencapture -o -l <window id>`. Sync the home server to fill the sync log and its trace, and open studio's disk (`Command-Shift-D`), which the gallery has scanned, for the treemap and the rings. Take the iPhone app's disk from the Simulator, in dark appearance, on the demo fleet.

## Building a release locally

`scripts/bundle --release` does the same on this Mac with the signing identity from the login keychain and the `menagerie` notarytool keychain profile (set `MENAGERIE_NOTARY_PROFILE` to use another). It writes to `target/release/`. Publish only from the workflow, so every release is built from a commit on `main`.

## The iPhone app

`scripts/ios --archive` makes a signed release archive in `target/ios/Menagerie.xcarchive`, and `scripts/ios --upload` makes one and sends it to App Store Connect, where it appears in TestFlight. It never submits anything for review. Both sign with the Apple account in Xcode's settings.

The version is `MARKETING_VERSION` in `ios/project.yml`, apart from the Mac app's. The build number is the UTC minute of the archive. The packages are pinned in `ios/Package.resolved`: to raise them, update them in Xcode, copy the project's file back there, and read what changed.

Before an upload:

- Check `ios/Menagerie/PrivacyInfo.xcprivacy` against any new use of an API Apple wants a reason for, in the app or a package.
- Check that `site/src/pages/privacy.astro` still says what the apps keep and connect to. The app links to it, and to the support page, at `menagerie.richardb.me`.
- Go through the demo, which is what App Review sees: every feature has to work there.

## One-time setup

The workflow reads these secrets from the repository's `release` environment, which only `main` can deploy to. `HOMEBREW_TAP_TOKEN` is optional; the others are required.

| Secret | Value |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64`, `DEVELOPER_ID_P12_PASSWORD` | The `Developer ID Application: Richard Borcsik (S64PDPJKMJ)` certificate with its private key, as a `.p12` |
| `ASC_KEY_P8_BASE64`, `ASC_KEY_ID`, `ASC_ISSUER_ID` | An App Store Connect team API key, which notarytool signs in with |
| `HOMEBREW_TAP_TOKEN` | A fine-grained personal access token for `richard-better/homebrew-tap` only, with read and write access to Actions |

TrainStack's Ride release uses the same certificate, key and token under the same names, so the values can be reused. To set them:

1. In Keychain Access, open the login keychain's My Certificates tab, which pairs each certificate with its private key. Export `Developer ID Application: Richard Borcsik (S64PDPJKMJ)` as a `.p12` with a password.
2. Find the team key's `AuthKey_<key ID>.p8` and the issuer ID under Users and Access, Integrations, App Store Connect API. A key with the Developer role or higher can notarize.
3. Run:

   ```sh
   scripts/set-release-secrets DeveloperID.p12 AuthKey_XXXXXXXXXX.p8
   ```

   It asks for the `.p12`'s password, the issuer ID and, optionally, the tap token. It checks the `.p12` with the same import the workflow runs, then sets the secrets. Delete the `.p12` afterwards. Paste the values only into its prompts, never into chat, files or command arguments.

The Developer ID certificate expires in September 2031.
