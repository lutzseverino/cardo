#!/usr/bin/env python3
"""Check Cardo's PR policy alongside Repo Canon metadata validation."""

from __future__ import annotations

import importlib.util
import json
import os
import pathlib
import subprocess
import tempfile
import unittest


POLICY_PATH = pathlib.Path(__file__).with_name("check-pr-policy.py")
SPEC = importlib.util.spec_from_file_location("check_pr_policy", POLICY_PATH)
assert SPEC and SPEC.loader
POLICY = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(POLICY)

BODY = """## Summary
Check service contracts against the base.
## Evidence
The compatibility fixtures passed.
## Merge Danger
Revert the check if it blocks compatible changes.
## Related issue
Closes #36
"""


class PullRequestPolicyTest(unittest.TestCase):
    def assert_metadata(
        self, title: str, body: str, expected: int = 0, *, author: str = "contributor"
    ) -> None:
        validator = POLICY_PATH.with_name("validate.mjs")
        event = {
            "action": "opened",
            "pull_request": {"title": title, "body": body, "user": {"login": author}},
        }
        with tempfile.TemporaryDirectory() as directory:
            request = pathlib.Path(directory) / "event.json"
            request.write_text(json.dumps(event))
            result = subprocess.run(
                ["node", validator, "pr-metadata"],
                env={
                    "PATH": os.environ["PATH"],
                    "GITHUB_EVENT_NAME": "pull_request_target",
                    "GITHUB_EVENT_PATH": str(request),
                },
                capture_output=True,
                text=True,
            )
        self.assertEqual(expected, result.returncode, result.stderr)

    def test_additive_change_needs_no_breaking_marker(self) -> None:
        title = "refactor(openapi): enforce contract compatibility"
        self.assert_metadata(title, BODY)
        self.assertEqual([], POLICY.validate(title, BODY, "contributor"))

    def test_direct_change_needs_a_reason_instead_of_an_issue(self) -> None:
        title = "chore: release Cardo 0.1.0"
        for reference, expected in (
            ("Direct change: release requested by the maintainer.", 0),
            ("Direct change:", 1),
            ("", 1),
        ):
            body = BODY.replace("Closes #36", reference)
            with self.subTest(reference):
                self.assert_metadata(title, body, expected)

    def test_lowercase_action_is_still_required(self) -> None:
        self.assertTrue(POLICY.validate("chore: Update contracts", BODY, "contributor"))

    def test_break_requires_all_three_markers(self) -> None:
        errors = POLICY.validate(
            "refactor(openapi): enforce contract compatibility",
            BODY,
            "contributor",
            True,
        )

        self.assertEqual(3, len(errors))

    def test_break_accepts_conventional_and_issue_backed_markers(self) -> None:
        body = BODY + """
## Impact
The old route is removed.
## Migration
Use the replacement route before upgrading.

BREAKING CHANGE: clients must migrate before upgrading.
OpenAPI-Migration: #36
"""
        title = "refactor(openapi)!: enforce contract compatibility"
        self.assert_metadata(title, body)
        self.assertEqual([], POLICY.validate(title, body, "contributor", True))

    def test_dependabot_remains_exempt_from_unrelated_policy(self) -> None:
        self.assertEqual([], POLICY.validate("", "", "dependabot[bot]"))

    def test_only_dependabot_can_omit_metadata_on_a_dependency_bump(self) -> None:
        title = "chore(deps): bump actions/checkout from 6 to 7"
        body = "Bumps actions/checkout from 6 to 7."
        self.assert_metadata(title, body, author="dependabot[bot]")
        self.assertEqual([], POLICY.validate(title, body, "dependabot[bot]"))
        self.assert_metadata(title, body, expected=1)

    def test_dependabot_cannot_bypass_breaking_approval(self) -> None:
        errors = POLICY.validate("build(deps): update", "", "dependabot[bot]", True)

        self.assertEqual(3, len(errors))

    def test_dependabot_can_supply_breaking_approval_without_unrelated_boilerplate(self) -> None:
        title = "build(deps)!: update dependency"
        body = "BREAKING CHANGE: clients must migrate.\nOpenAPI-Migration: #36\n"
        self.assert_metadata(title, body, author="dependabot[bot]")
        self.assertEqual([], POLICY.validate(title, body, "dependabot[bot]", True))


if __name__ == "__main__":
    unittest.main()
