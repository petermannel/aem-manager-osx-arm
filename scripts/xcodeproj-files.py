#!/usr/bin/env python3
"""Add or remove Swift files of the aem-manager-osx app target in project.pbxproj.

Usage: xcodeproj-files.py add|remove aem-manager-osx/File.swift [...]

Files must live directly in the aem-manager-osx/ group folder.
"""
import os
import re
import secrets
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PBX = os.path.join(ROOT, "aem-manager-osx.xcodeproj", "project.pbxproj")
GROUP_PREFIX = "aem-manager-osx/"


def new_id(text):
    while True:
        candidate = secrets.token_hex(12).upper()
        if candidate not in text:
            return candidate


def group_children_anchor(text):
    """Return the index right after 'children = (' of the group whose path is aem-manager-osx."""
    m = re.search(r"\n\t\t[0-9A-F]{24} /\* aem-manager-osx \*/ = \{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n", text)
    if not m:
        sys.exit("aem-manager-osx group not found")
    return m.end()


def sources_files_anchor(text):
    m = re.search(r"isa = PBXSourcesBuildPhase;\n\t\t\tbuildActionMask = \d+;\n\t\t\tfiles = \(\n", text)
    if not m:
        sys.exit("Sources build phase not found")
    return m.end()


def add(text, name):
    if f"/* {name} */" in text:
        sys.exit(f"{name} is already in the project")
    ref, build = new_id(text), new_id(text)
    text = text.replace(
        "/* End PBXBuildFile section */",
        f"\t\t{build} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};\n"
        "/* End PBXBuildFile section */", 1)
    text = text.replace(
        "/* End PBXFileReference section */",
        f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; "
        f"path = {name}; sourceTree = \"<group>\"; }};\n"
        "/* End PBXFileReference section */", 1)
    i = group_children_anchor(text)
    text = text[:i] + f"\t\t\t\t{ref} /* {name} */,\n" + text[i:]
    i = sources_files_anchor(text)
    text = text[:i] + f"\t\t\t\t{build} /* {name} in Sources */,\n" + text[i:]
    return text


def remove(text, name):
    if f"/* {name} */" not in text:
        sys.exit(f"{name} is not in the project")
    esc = re.escape(name)
    lines = [l for l in text.split("\n")
             if not re.search(rf"/\* {esc}( in Sources)? \*/", l)]
    return "\n".join(lines)


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("add", "remove"):
        sys.exit(__doc__)
    with open(PBX) as f:
        text = f.read()
    for path in sys.argv[2:]:
        if not path.startswith(GROUP_PREFIX) or "/" in path[len(GROUP_PREFIX):]:
            sys.exit(f"{path}: must be directly in {GROUP_PREFIX}")
        name = path[len(GROUP_PREFIX):]
        text = add(text, name) if sys.argv[1] == "add" else remove(text, name)
    with open(PBX, "w") as f:
        f.write(text)


if __name__ == "__main__":
    main()
