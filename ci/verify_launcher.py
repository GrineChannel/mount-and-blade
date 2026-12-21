#!/usr/bin/env python3
"""Verify the MAIN/LAUNCHER intent in aapt's actual decoded APK manifest.

Godot uses an exported activity-alias targeting a non-exported game activity.
Some versions of aapt omit activity aliases from "dump badging".
"""
import re
import sys
from pathlib import Path


def decode_tree(lines):
    root = {"tag": "", "attrs": {}, "children": []}
    stack = [(-1, root)]
    for line in lines:
        element = re.match(r"^(\s*)E: ([\w:-]+)(?:\s|$)", line)
        if element:
            indent = len(element[1])
            while stack[-1][0] >= indent:
                stack.pop()
            node = {"tag": element[2], "attrs": {}, "children": []}
            stack[-1][1]["children"].append(node)
            stack.append((indent, node))
        else:
            attr = re.match(r"^\s*A: ([\w:-]+)(?:\([^)]*\))?=(.*)$", line)
            if attr:
                value = attr[2]
                if value.startswith('"'):
                    value = value.split('"', 2)[1]
                elif value.startswith("(type 0x12)"):
                    value = "true" if int(value.split(")", 1)[1], 16) else "false"
                stack[-1][1]["attrs"][attr[1]] = value
    return root


def children(node, tag):
    return [child for child in node["children"] if child["tag"] == tag]


def enabled(node):
    return node["attrs"].get("android:enabled", "true") != "false"


def qualify(name, package):
    if name.startswith("."):
        return package + name
    return name if "." in name else package + "." + name


def launchers(root):
    for manifest in children(root, "manifest"):
        package = manifest["attrs"].get("package", "")
        for app in children(manifest, "application"):
            if not enabled(app):
                continue
            activities = {
                qualify(a["attrs"].get("android:name", ""), package): a
                for a in children(app, "activity") if a["attrs"].get("android:name")
            }
            for entry in app["children"]:
                if entry["tag"] not in ("activity", "activity-alias"):
                    continue
                attrs = entry["attrs"]
                name = attrs.get("android:name")
                if not name or not enabled(entry) or attrs.get("android:exported") != "true":
                    continue
                if entry["tag"] == "activity-alias":
                    target = activities.get(qualify(attrs.get("android:targetActivity", ""), package))
                    if not target or not enabled(target):
                        continue
                for intent in children(entry, "intent-filter"):
                    actions = {n["attrs"].get("android:name") for n in children(intent, "action")}
                    categories = {n["attrs"].get("android:name") for n in children(intent, "category")}
                    if "android.intent.action.MAIN" in actions and "android.intent.category.LAUNCHER" in categories:
                        yield f"{entry['tag']}: {qualify(name, package)}"
                        break


if __name__ == "__main__":
    result = list(launchers(decode_tree(Path(sys.argv[1]).read_text().splitlines())))
    if not result:
        sys.exit("APK lacks an enabled, exported MAIN/LAUNCHER activity or alias targeting an enabled activity")
    print("Manifest launcher:", ", ".join(result))
