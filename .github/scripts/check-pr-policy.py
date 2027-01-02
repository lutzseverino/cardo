#!/usr/bin/env python3
"""Check Cardo titles and OpenAPI breaks. Repo Canon checks general PR metadata."""

from __future__ import annotations

import os
import re
import sys


ALLOWED_TYPES = "feat|fix|docs|refactor|test|build|ci|chore|perf|style|revert"
TITLE = re.compile(
    rf"^(?:{ALLOWED_TYPES})(?:\([a-z0-9][a-z0-9._/-]*\))?(?P<breaking>!)?: [a-z0-9].+$"
)
BREAKING_FOOTER = re.compile(r"(?im)^BREAKING CHANGE:\s+\S.+$")
OPENAPI_MIGRATION = re.compile(r"(?im)^OpenAPI-Migration: #[1-9][0-9]*\s*$")
EXEMPT_AUTHORS = {"dependabot[bot]"}


def validate(
    title: str, body: str, author: str, openapi_breaking: bool = False
) -> list[str]:
    errors: list[str] = []
    subject = TITLE.fullmatch(title)
    if author not in EXEMPT_AUTHORS and not subject:
        errors.append("use a Conventional Commit title with a lowercase action")
    if openapi_breaking:
        if not subject or not subject["breaking"]:
            errors.append("breaking OpenAPI changes require ! in the pull-request title")
        if not BREAKING_FOOTER.search(body):
            errors.append("breaking OpenAPI changes require a BREAKING CHANGE: footer")
        if not OPENAPI_MIGRATION.search(body):
            errors.append(
                "breaking OpenAPI changes require an issue-backed OpenAPI-Migration: #123 line"
            )
    return errors


def main() -> int:
    errors = validate(
        os.environ.get("PR_TITLE", ""),
        os.environ.get("PR_BODY", ""),
        os.environ.get("PR_AUTHOR", ""),
        os.environ.get("OPENAPI_BREAKING", "").lower() in {"1", "true", "yes"},
    )
    if errors:
        print("Pull-request policy failed:", file=sys.stderr)
        for error in errors:
            print(f"- {error}", file=sys.stderr)
        return 1
    print("Pull-request policy passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
