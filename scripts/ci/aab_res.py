#!/usr/bin/env python3
"""Resource-id helpers for scripts/ci/stamp-android.sh (stdlib only). Both read
protobuf text, as `protoc --decode` prints aapt's formats.

  aab_res.py table <resources.txt>   every resource as "0x7f0e0001 string/app_name", sorted
  aab_res.py refs <manifest.txt>     the app resources (0x7f...) a manifest points at, sorted

stamp-android.sh swaps in a landscape's own compiled manifest, which points at
resources by id: these let it prove every landscape shares one resource table
and that the donor's (shrunk) table still has each resource the manifest uses.
"""
import re
import sys

OPEN = re.compile(r"^\s*([a-z_]+) \{$")
FIELD = re.compile(r'^\s*([a-z_]+): (.*)$')
APP_PACKAGE = 0x7F


def blocks(path):
    """Yields (stack of open block names, field, value) for every field line,
    and (stack, None, None) as each block opens. Text format leaves out fields
    holding 0, so ids default to 0 when their line is missing."""
    stack = []
    with open(path) as f:
        for line in f:
            if m := OPEN.match(line):
                stack.append(m.group(1))
                yield stack, None, None
            elif line.strip() == "}":
                stack.pop()
            elif m := FIELD.match(line):
                yield stack, m.group(1), m.group(2)


def table(path):
    pkg = typ = entry = None
    type_name = entry_name = None
    out = set()
    for stack, field, value in blocks(path):
        where = stack[-2:]
        if field is None:
            if where == ["type", "entry"]:
                entry, entry_name = 0, None
            elif where == ["package", "type"]:
                typ = 0
            elif stack[-1:] == ["package"]:
                pkg = 0
        elif where == ["package", "package_id"] and field == "id":
            pkg = int(value)
        elif where == ["type", "type_id"] and field == "id":
            typ = int(value)
        elif stack[-1:] == ["type"] and field == "name":
            type_name = value.strip('"')
        elif where == ["entry", "entry_id"] and field == "id" and stack[-3:-2] == ["type"]:
            entry = int(value)
        elif stack[-1:] == ["entry"] and stack[-2:-1] == ["type"] and field == "name":
            entry_name = value.strip('"')
            out.add(f"0x{(pkg << 24) | (typ << 16) | entry:08x} {type_name}/{entry_name}")
    print("\n".join(sorted(out)))


def refs(path):
    out = set()
    for stack, field, value in blocks(path):
        if field and stack[-1:] == ["ref"] and field == "id" and int(value) >> 24 == APP_PACKAGE:
            out.add(f"0x{int(value):08x}")
    print("\n".join(sorted(out)))


if __name__ == "__main__":
    cmd, arg = sys.argv[1:]
    {"table": table, "refs": refs}[cmd](arg)
