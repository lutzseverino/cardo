# Release Cardo

A release is a pull request that adds the version's `CHANGELOG.md` section, and
an annotated `v1.2.3` tag on its merge commit. Pushing the tag starts the
`Release` workflow, which does everything else.

## Steps

1. Merge a pull request that adds a `## 1.2.3` section at the top of
   `CHANGELOG.md`. There is no version to set: the POMs take `revision` from
   outside and default to a `SNAPSHOT`, so the tag is the version.
2. Tag the merge commit and push the tag.

The workflow checks the tag and the section, validates and builds the revision,
and then publishes in this order:

1. the signed libraries and contracts to Maven Central;
2. the private Identity, Invite, and Billing images to GHCR;
3. after proving that the images can't be pulled anonymously, the GitHub release
   with the changelog section as its notes and all evidence attached.

Central usually needs minutes, but the workflow waits up to three hours.

### Recover A Failed Run

Use GitHub's **Re-run failed jobs** on the same run. The signed bundle, the start
of each Central upload, and Central's answer are artifacts of that run, so a
later attempt continues what an earlier one began:

- A running Central deployment is followed, not uploaded again. If it failed or
  Central refused the upload, nothing was published and the same signed bundle
  is sent again.
- If an upload broke off without an answer, the next attempt gives Central an
  hour to show the version. After that it sends the same signed bundle; Central
  accepts a version only once.
- An image tag that already exists must hold the rebuilt image's exact content.

Release the next version instead when the workflow reports different bytes on
Central, different content under an image tag, or a bundle that Central rejects
for its contents. Do the same after any public exposure of a runtime image:
deleting the package contains the exposure but doesn't undo it.

GitHub allows re-runs for 30 days.

### Set Up Publication Once

- The Central namespace `io.github.lutzseverino` is verified for the publishing
  account, and the signing public key is on a public key server.
- The GitHub environment `release` allows only `v*` tags, has no reviewer, and
  holds these secrets:
  - `CENTRAL_TOKEN_USERNAME` and `CENTRAL_TOKEN_PASSWORD`
  - `GPG_PRIVATE_KEY` and `GPG_PASSPHRASE`
  - `GHCR_PUBLISH_TOKEN`, owned by `lutzseverino`, with `write:packages`
  - `GHCR_PULL_TOKEN`, with only `read:packages`
- `v*` tags are protected against changes and deletion, GitHub releases are
  immutable, and Dependabot alerts are on.
- The GHCR packages `cardo/identity`, `cardo/invite`, and `cardo/billing` are
  private and not linked to any repository, including this one. Never make them
  public: GHCR can't reverse that. Each deployment repository gets package
  `Read` access and pulls with its own `GITHUB_TOKEN`.

## Verification

- The `Release` run is green. Its `verify-private-runtime` job has then compiled
  a fresh consumer against Central, been denied every image anonymously, and
  pulled every image with `GHCR_PULL_TOKEN`.
- The GitHub release `Cardo 1.2.3` carries `release-manifest.json`,
  `central-bundle.zip`, `checksums.sha256`, `vulnerability-report.json`, and one
  CycloneDX inventory per image.
