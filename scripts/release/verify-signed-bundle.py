#!/usr/bin/env python3
"""Prove that a signed Central bundle holds exactly the validated candidate."""

import hashlib
import pathlib
import sys
import zipfile


CHECKSUMS = (".md5", ".sha1", ".sha256", ".sha512")


def entries(path: pathlib.Path) -> dict[str, str]:
    try:
        with zipfile.ZipFile(path) as archive:
            names = [name for name in archive.namelist() if not name.endswith("/")]
            if not names or len(names) != len(set(names)):
                raise SystemExit(f"Central bundle {path} has empty or duplicate entries")
            return {
                name: hashlib.sha256(archive.read(name)).hexdigest()
                for name in names
                if not name.endswith(CHECKSUMS)
            }
    except (OSError, zipfile.BadZipFile) as error:
        raise SystemExit(f"cannot read Central bundle {path}: {error}")


def main() -> int:
    if len(sys.argv) != 3:
        print(f"usage: {sys.argv[0]} <candidate-bundle> <signed-bundle>", file=sys.stderr)
        return 2
    candidate = entries(pathlib.Path(sys.argv[1]))
    signed = entries(pathlib.Path(sys.argv[2]))
    signatures = {name for name in signed if name.endswith(".asc")}
    if {name: digest for name, digest in signed.items() if name not in signatures} != candidate:
        raise SystemExit("signed Central bundle differs from the validated candidate")
    if signatures != {f"{name}.asc" for name in candidate}:
        raise SystemExit("signed Central bundle does not carry one signature per file")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
