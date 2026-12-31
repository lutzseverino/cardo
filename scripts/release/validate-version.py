#!/usr/bin/env python3

import re
import sys


NUMBER = r"(?:0|[1-9][0-9]*)"

if len(sys.argv) != 2:
    print(f"usage: {sys.argv[0]} <version>", file=sys.stderr)
    raise SystemExit(2)
if not re.fullmatch(rf"{NUMBER}\.{NUMBER}\.{NUMBER}", sys.argv[1], re.ASCII):
    print(f"release version must look like 1.2.3, without a suffix: {sys.argv[1]}", file=sys.stderr)
    raise SystemExit(1)
