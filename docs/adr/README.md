# Architecture decisions

These records explain the choices that shape Cardo and the tradeoffs behind them.

- [0001 Embedded authorization](0001-keep-authorization-embedded-until-it-owns-http.md): Keep grant staging in the caller's transaction.
- [0002 Identity credential setup](0002-use-durable-identity-credential-setup-sagas.md): Recover interrupted credential changes.
- [0003 Browser session exchange](0003-exchange-browser-sessions-at-product-boundaries.md): Issue access tokens at product boundaries.
- [0004 UMA adapters](0004-bind-uma-adapters-to-catalog-owners.md): Bind each adapter to the owner of the resource catalog.
- [0005 Browser session lifetimes](0005-own-browser-session-lifetimes-in-identity.md): Let Identity control session expiry.
