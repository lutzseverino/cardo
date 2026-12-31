#!/usr/bin/env python3
"""Reject a previous release manifest that cannot serve as a comparison baseline.

The manifest alone decides what the previous release contained: whatever it does
not list is new. A damaged manifest must therefore fail here instead of making
released artifacts look new.
"""

import json
import pathlib
import re
import sys


SHA256 = re.compile(r"[0-9a-f]{64}")
REPOSITORY = "https://repo1.maven.org/maven2/io/github/lutzseverino/cardo/"
CONTRACT_ROOT = "META-INF/cardo/openapi/"


def problem(manifest: object) -> str | None:
    if not isinstance(manifest, dict) or manifest.get("schemaVersion") != 1:
        return "it must be an object with schemaVersion 1"
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", str(manifest.get("version"))):
        return "version is invalid"
    if not re.fullmatch(r"[0-9a-f]{40}", str(manifest.get("sourceRevision"))):
        return "sourceRevision is invalid"

    maven = manifest.get("maven")
    artifacts = maven.get("artifacts") if isinstance(maven, dict) else None
    if not isinstance(artifacts, list) or not artifacts:
        return "maven.artifacts must be a nonempty list"
    names = set()
    for artifact in artifacts:
        name = artifact.get("artifactId") if isinstance(artifact, dict) else None
        if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name):
            return "maven.artifacts has an entry without a valid artifactId"
        if name in names:
            return f"maven.artifacts lists {name} twice"
        names.add(name)
        if not located(artifact):
            return f"maven.artifacts entry {name} lacks a valid url or sha256"

    contracts = manifest.get("openapiContracts")
    if not isinstance(contracts, dict) or not located(contracts):
        return "openapiContracts lacks a valid url or sha256"
    documents = contracts.get("documents")
    if not isinstance(documents, list) or not documents:
        return "openapiContracts.documents must be a nonempty list"
    names = set()
    for document in documents:
        name = document.get("document") if isinstance(document, dict) else None
        if not isinstance(name, str) or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name):
            return "openapiContracts.documents has an entry without a valid document name"
        if name in names:
            return f"openapiContracts.documents lists {name} twice"
        names.add(name)
        path = document.get("path")
        if (
            not isinstance(path, str)
            or not path.startswith(CONTRACT_ROOT)
            or ".." in pathlib.PurePosixPath(path).parts
            or not SHA256.fullmatch(str(document.get("sha256")))
        ):
            return f"openapiContracts.documents entry {name} lacks a valid path or sha256"
    return None


def located(entry: dict) -> bool:
    return str(entry.get("url")).startswith(REPOSITORY) and bool(
        SHA256.fullmatch(str(entry.get("sha256")))
    )


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <previous-release-manifest>", file=sys.stderr)
        return 2
    try:
        manifest = json.loads(pathlib.Path(sys.argv[1]).read_text())
    except (OSError, ValueError) as error:
        raise SystemExit(f"cannot read the previous release manifest: {error}")
    found = problem(manifest)
    if found:
        raise SystemExit(f"previous release manifest is malformed: {found}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
