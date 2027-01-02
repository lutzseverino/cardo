# Using Cardo

Cardo provides identity, authorization, invitations and billing for teams building and operating Spring Boot applications.

## Integration

- [Product integration](product-integration.md): Choose libraries and assign responsibilities between services and products.
- [Run the reference stack](run-reference-stack.md): Try the services together in a local environment.
- [Browser sessions and product tokens](browser-sessions.md): Exchange browser credentials for product access.
- [Data protection contracts](data-protection-contracts.md): Mark personal data and apply audit fields.
- [Set up Stripe billing](set-up-stripe-billing.md): Configure checkout, webhooks and entitlements.

## Authorization

- [Permissions](permissions.md): Decide which product owns each permission.
- [Embed authorization](embed-authorization.md): Wire grant staging into product transactions.
- [Authorization grants](authorization-grants.md): Trace a grant from planning through convergence.
- [Migrate invitation grants](migrate-invite-authorization-ownership.md): Move grant ownership to the product that owns the resource.
- [Keycloak provider contract](keycloak-provider-contract.md): Check provider settings and credential requirements.
- [Migrate Keycloak runtime credentials](migrate-keycloak-runtime-credentials.md): Switch existing deployments to the new credentials.
- [Roll out scoped service tokens](roll-out-scoped-service-tokens.md): Upgrade service callers in dependency order.

## Operations

- [Runtime properties](runtime-properties.md): Look up configuration keys and validation rules.
- [Runtime artifacts](runtime-artifacts.md): Run the executable JARs and container images.
- [Releases](releases.md): Match library versions to images and check compatibility.
- [Roll back a release](rollback-cardo.md): Restore a known working deployment.
- [Operate durable workflows](operate-durable-workflows.md): Inspect and repair persisted work.
- [Repair billing customer provisioning](repair-billing-customer-provisioning.md): Recover interrupted customer setup.
