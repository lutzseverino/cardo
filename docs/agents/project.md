# Cardo project guidance

- Branch from `main`. Keep changes within the requested scope and preserve
  existing module boundaries and behavior unless the task changes them.
- Use the Maven wrapper and the pinned npm contract tools. Keep durable rules
  in tests, tooling and documentation.
- Edit the [OpenAPI sources](../development/openapi-contract-changes.md)
  and regenerate clients. Never edit generated clients directly.
- Start the pull request title's imperative summary in lowercase. For an
  intentional OpenAPI break, retain the compatibility report and include
  `!` in the title, a `BREAKING CHANGE:` footer and an `OpenAPI-Migration: #N`
  line naming the migration issue.
- Follow the [Cardo release procedure](../development/release-cardo.md).
  Only release pull requests change `CHANGELOG.md`.
