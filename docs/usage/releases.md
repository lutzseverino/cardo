# Releases

This reference defines Cardo's public product-integration surface, private
runtime surface, and immutable release identity. One release is one SemVer and
one full Git revision across Central artifacts, private images, the Git tag,
and the release manifest.

## Public Maven Surface

Products import `io.github.lutzseverino.cardo:cardo-bom:${cardo.version}` and
choose only the libraries they need. The BOM manages exactly:

- `common-api`
- `common`
- `cardo-openapi-contracts`
- `authorization-keycloak-client`
- `authorization-security`
- `authorization`
- `identity-client`
- `identity-client-http`
- `identity-product-auth`
- `invite-client`
- `invite-client-http`
- `billing-client`
- `billing-client-http`

Authorization remains public deliberately because products embed its mechanics
in product-owned transactions. Products still own resource catalogs, actions,
tenant meaning, permissions, and domain policy. Public artifacts contain no
credentials, deployment topology, environment state, or product rules.

`cardo-openapi-contracts` contains these byte-for-byte resources:

- `META-INF/cardo/openapi/common/openapi/errors.yaml`
- `META-INF/cardo/openapi/identity/openapi/identity.yaml`
- `META-INF/cardo/openapi/invite/openapi/invite.yaml`
- `META-INF/cardo/openapi/billing/openapi/billing.yaml`

Their relative layout preserves shared-error references after extraction. The
same JAR bytes and document checksums are the durable OpenAPI compatibility
baseline. Consumers resolve or extract this artifact from Central; release
assets and a Cardo checkout are not required.

The root `cardo` reactor/build parent, `openapi-support` and its tests
classifier, the executable Identity/Invite/Billing JARs, and
`integration-reference-stack` are explicitly denied from Central. Published
POMs are flattened, self-contained, and do not resolve the private root parent.

Every public JAR has its POM, binary JAR, source JAR, Javadoc JAR, CycloneDX
inventory, signatures, and Central checksums. Binary manifests carry
`Implementation-Version` and the full `Build-Revision`; every staged POM carries
the same revision in its SCM tag.

Example product consumption requires neither a Cardo checkout nor private
credentials:

```xml
<dependencyManagement>
  <dependencies>
    <dependency>
      <groupId>io.github.lutzseverino.cardo</groupId>
      <artifactId>cardo-bom</artifactId>
      <version>${cardo.version}</version>
      <type>pom</type>
      <scope>import</scope>
    </dependency>
  </dependencies>
</dependencyManagement>
<dependencies>
  <dependency>
    <groupId>io.github.lutzseverino.cardo</groupId>
    <artifactId>identity-client</artifactId>
  </dependency>
</dependencies>
```

## Private Runtime Surface

The exact private image tags are:

- `ghcr.io/lutzseverino/cardo/identity:${version}`
- `ghcr.io/lutzseverino/cardo/invite:${version}`
- `ghcr.io/lutzseverino/cardo/billing:${version}`

Images are private from their first push. Existing packages must already report
REST visibility `private`; a new package must report `private` immediately after
its first push. The packages remain unlinked from every repository, and the
public source repository is not granted Actions access. Cardo never invokes a
visibility-changing or package-access API. `latest`, floating major/minor tags,
and multi-platform manifests are outside this slice.

Deployment repositories receive package `Read` access and pull the immutable
`name@sha256:...` reference from an approved manifest with their own scoped
credentials. Cardo publication uses the protected `GHCR_PUBLISH_TOKEN`, never
the workflow `GITHUB_TOKEN`, for package API reads and pushes. Before package
metadata is trusted, the token's current-user response must identify the
intended `lutzseverino` owner. Its protected post-publication verification uses
a separate `GHCR_PULL_TOKEN` limited to `read:packages`; its automatic
`GITHUB_TOKEN` has only `contents: read`.
Deployment repositories own credentials, configuration, rollout, rollback, and
environment evidence; Cardo publication never deploys.

## Versioning And Compatibility

Versions are `1.2.3`, without suffixes. The annotated `v1.2.3` tag is the only
place a version is set: the checkout remains at a `SNAPSHOT`, and the release
workflow injects `revision` from the tag without rewriting any POM.

The `0.1.0-rc` versions on Central were release candidates and must not be used
for new work.

Each release is compared with the latest stable release before it. That
release's manifest alone decides what it contained:

- An artifact or contract the manifest does not list is new and is not compared.
- Everything it lists must still download and match its recorded hash.
- An artifact it lists that is no longer published is an incompatible change.
- A malformed manifest stops the release.

japicmp compares the public Java library JARs. OpenAPI comparison extracts the
previous `cardo-openapi-contracts` JAR and compares its documents with the
current contracts.

An intentional Java break needs `!`, a `BREAKING CHANGE:` footer with impact
and migration, and `Java-Migration: #N` in one squash commit. OpenAPI breaks use
the same title/footer requirements plus `OpenAPI-Migration: #N`. Ordinary
removal requires deprecation in at least one released minor first.

## Release Evidence

`release-manifest.json` records the version, revision, previous stable release,
public Maven coordinates and hashes, the contract artifact and document hashes,
and private image identities. It is attached to the GitHub release with the
signed Central bundle, checksums, vulnerability report, and image inventories.

The current public MIT repository means any runtime manifest, digest, SBOM, or
vulnerability evidence attached to its GitHub release is publicly disclosed.
It must contain no credentials, configuration, topology, or environment state.
Before future proprietary runtime work or repository-boundary changes, move
runtime evidence behind access control; public Central bytes and contracts stay
public permanently.

Before Central receives anything, every runtime package must be absent or private
and unlinked from every repository. The validation and publication jobs build
each image independently and require identical content IDs and normalized
inventories before a registry write. Every package must again report private and
unlinked after its push. Image digest attestations are retained in GitHub's
attestation store but are not pushed to GHCR.

The GitHub release is created only after GHCR denied anonymous access to every
exact digest. Either its token endpoint answers `401` with an `UNAUTHORIZED`
errors entry, or it issues an anonymous token and the manifest request with that
token gets this answer. Any other response, including a network failure, does not
prove privacy and stops the release. The same job then pulls every digest with
the scoped pull token.

Dependabot and dependency review own dependency findings. Open high or critical
findings block release unless `release/vulnerability-exceptions.json` has an
owned, time-bounded exception. Critical findings are triaged within one business
day and high findings within three; an exception must name its alert, owner,
reason, tracking issue, and expiry.
