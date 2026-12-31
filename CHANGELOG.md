# Changelog

## 0.1.0

The first stable release of Cardo. It replaces the `0.1.0-rc` candidates and
runs on Spring Boot 4.2.1.

### Moving from 0.1.0-rc.5

- **Use Spring Boot 4.1 or later.** `identity-product-auth` refers to
  `OAuth2ResourceServerAutoConfiguration` at its new location, which also
  removes the `TypeNotPresentException` warning at startup.
- **Users must sign in again.** Browser sessions created by an older Identity
  are not carried over.
- **Identity adds one table** in Flyway migration `V7`. It runs at startup.
- **Set service bindings as environment variables.** The service images no
  longer include Spring Cloud Bindings, so mounted bindings are ignored.
- Billing stays on Stripe's `clover` API release train, so webhook endpoints
  need no change.

### New

- Identity owns how long a browser session lasts. Session responses gain
  `browserSession` with the server time, the start, the idle and absolute
  deadlines and whether the session can be refreshed. The top-level
  `expiresAt` still describes the authorization credential.
- Sessions end after 30 minutes without use and after 8 hours in any case.
  Change this with `IDENTITY_BROWSER_SESSION_IDLE_TIMEOUT` and
  `IDENTITY_BROWSER_SESSION_ABSOLUTE_TIMEOUT`.
- Creating or refreshing a session can now also return `409`.

### Fixed

- Keycloak token, revocation and introspection requests always state that they
  are forms. On Spring Boot 4.2, 0.1.0-rc.5 sent them as `multipart/form-data`,
  which Keycloak rejects.
