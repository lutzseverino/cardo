# Cardo development

Use this guide to build, test and maintain Cardo from the repository root.

## Setup and validation

Use JDK 21, the checked-in Maven wrapper, Node.js 24 with npm, Python 3 and
Docker for integration tests. Run `npm ci` to install the pinned OpenAPI tools.
Run `./mvnw test` while iterating and `./mvnw install` if another project needs
the local snapshot.

Before review, run the documentation, policy, contract and Maven checks.
The contract fixtures need `oasdiff` 1.24.0 on the path.

```sh
node operations/repo-canon.mjs check
python3 .github/scripts/test-check-pr-policy.py
npm run openapi:fixtures
npm run openapi:bundle
./mvnw --batch-mode --no-transfer-progress verify
```

[CI](../../.github/workflows/ci.yml) also compares contracts with the pull
request base, runs release fixtures and smoke-tests the runtime artifacts
and reference stack. Only release pull requests change `CHANGELOG.md`.

## Projects and architecture

- [Projects](projects.md): Find each Maven module, its responsibilities and local documentation.
- [Application boundaries](application-boundaries.md): Decide who owns behavior and which dependencies may cross a boundary.
- [Application boundary data flow](application-boundary-data-flow.md): Follow a request through a service to its response.
- [Cardo boundary layout](cardo-application-boundary-layout.md): Apply the boundary rules to Cardo packages.
- [Method naming](method-naming.md): Pick names for operations and conversions.

## Maintenance

- [OpenAPI contract changes](openapi-contract-changes.md): Check runtime parity and document breaking changes.
- [Generated client code](generated-client-code.md): Fix client generation at the source.
- [Release Cardo](release-cardo.md): Prepare a release and recover a failed publication.
- [Documentation templates](templates/README.md): Choose a starting point for a guide, reference or decision.
