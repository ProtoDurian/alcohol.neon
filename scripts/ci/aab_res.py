#!/usr/bin/env python3
"""Resource-id helpers for scripts/ci/stamp-android.sh (stdlib only). Both read
protobuf text, as `protoc --decode` prints aapt's formats.

  aab_res.py table <resources.txt>   every resource as "0x7f0e0001 string/app_name", sorted
  aab_res.py valued <resources.txt>  the ids of resources that still have a value, sorted
  aab_res.py refs <manifest.txt>     the app resources (0x7f...) a manifest points at, sorted

stamp-android.sh swaps in a landscape's own compiled manifest, which points at
resources by id: these let it prove every landscape shares one resource table
and that the donor's (shrunk) table still has a value for each resource the
manifest uses.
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


def entries(path):
    """Yields (id, "type/name", has a value) for every resource entry. Resource
    shrinking keeps an unused entry's name and id but drops its values."""
    pkg = typ = entry = None
    type_name = entry_name = None
    valued = False

    def done():
        if entry_name is not None:
            yield f"0x{(pkg << 24) | (typ << 16) | entry:08x}", f"{type_name}/{entry_name}", valued

    for stack, field, value in blocks(path):
        where = stack[-2:]
        if field is None:
            if where == ["type", "entry"]:
                yield from done()
                entry, entry_name, valued = 0, None, False
            elif where == ["entry", "config_value"] and stack[-3:-2] == ["type"]:
                valued = True
            elif where == ["package", "type"]:
                yield from done()
                entry_name = None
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
    yield from done()


def table(path):
    print("\n".join(sorted({f"{i} {name}" for i, name, _ in entries(path)})))


def valued(path):
    print("\n".join(sorted({i for i, _, has in entries(path) if has})))


def refs(path):
    out = set()
    for stack, field, value in blocks(path):
        if field and stack[-1:] == ["ref"] and field == "id" and int(value) >> 24 == APP_PACKAGE:
            out.add(f"0x{int(value):08x}")
    print("\n".join(sorted(out)))


if __name__ == "__main__":
    cmd, arg = sys.argv[1:]
    {"table": table, "valued": valued, "refs": refs}[cmd](arg)
