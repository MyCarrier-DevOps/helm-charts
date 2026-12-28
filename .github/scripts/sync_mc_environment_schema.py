#!/usr/bin/env python3
"""Copy mycarrier-helm's values schema into mc-environment's, as definitions.mycarrierHelm.

helm cannot resolve a relative $ref between charts, and it downloads a remote one on every render, so
mc-environment carries a copy. Run without arguments after a change to charts/mycarrier-helm/values.schema.json;
--check (CI) fails when the copy is stale or a $ref leaves the file.
"""
import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCE = ROOT / "charts/mycarrier-helm/values.schema.json"
TARGET = ROOT / "charts/mc-environment/values.schema.json"
NAME = "mycarrierHelm"
INDENT = "    "


def rebase(node):
    """Point the source's own #/ refs at their new place."""
    if isinstance(node, dict):
        return {k: f"#/definitions/{NAME}{v[1:]}" if k == "$ref" and isinstance(v, str) and v.startswith("#")
                else rebase(v) for k, v in node.items()}
    return [rebase(v) for v in node] if isinstance(node, list) else node


def refs(node):
    if isinstance(node, dict):
        if isinstance(node.get("$ref"), str):
            yield node["$ref"]
        node = list(node.values())
    if isinstance(node, list):
        for value in node:
            yield from refs(value)


def updated(source, target):
    """target's text with the value of definitions.mycarrierHelm replaced; the rest keeps its formatting."""
    copy = rebase({k: v for k, v in json.loads(source).items() if k != "$schema"})
    block = json.dumps(copy, indent=2, ensure_ascii=False).replace("\n", "\n" + INDENT)
    key = re.search(rf'^{INDENT}"{NAME}": ', target, re.M)
    if not key:
        sys.exit(f"{TARGET}: no definitions.{NAME}")
    _, end = json.JSONDecoder().raw_decode(target, key.end())
    return target[:key.end()] + block + target[end:]


def main():
    parser = argparse.ArgumentParser(add_help=False, allow_abbrev=False)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    target = TARGET.read_text(encoding="utf-8")
    new = updated(SOURCE.read_text(encoding="utf-8"), target)
    remote = sorted({r for r in refs(json.loads(new)) if not r.startswith("#")})
    if remote:
        sys.exit(f"{TARGET}: helm would download these on every render, use #/definitions/{NAME}/...: {remote}")
    if not args.check:
        TARGET.write_text(new, encoding="utf-8")
    elif new != target:
        sys.exit(f"{TARGET} has a stale copy of {SOURCE.name}: run python3 .github/scripts/{pathlib.Path(__file__).name} and commit")


if __name__ == "__main__":
    main()
