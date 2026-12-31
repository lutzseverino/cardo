# Contributing

Thank you for improving this repository.

## Change workflow

The standard flow is:

```text
(issue) -> branch -> commits -> pull request -> CI/review -> squash merge
      -> delete branch
```

Plan material behavior and architecture changes in an issue. A release or
another change the maintainer asks for directly needs none.

### Issue

Use the project-task form for planned work or the bug-report form for a defect.
Write a human-readable title in the form `[Area] Outcome` and make acceptance
and validation observable.

### Branch

Branch from current `main`. Any short name works, because it is deleted after
the merge.

### Commits and pull-request title

Use Conventional Commits:

```text
<type>(<optional-scope>)<optional-!>: <imperative lower-case summary>
```

The pull-request title follows the same format because it becomes the squash
commit subject. Use `!` and a `BREAKING CHANGE:` footer when applicable.

### Pull request

Open the pull request with `Closes #N`, or `Direct change: reason` when there is
no issue, and complete Summary, Motivation, Impact, and Validation. Keep the
change focused and update tests and documentation with the implementation.

Run the canonical validation command documented by this repository. CI must
pass before squash merge. Delete the branch after merge.

## Releases

[Release Cardo](docs/how-to/release-cardo.md) is the release procedure. Only a
release pull request changes `CHANGELOG.md`.
