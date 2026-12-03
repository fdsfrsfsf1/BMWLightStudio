#!/usr/bin/env python3
"""Static regression checks for the BMW Light Studio catalog and safety gate."""

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
models = (ROOT / "BMWLightStudio/Models.swift").read_text(encoding="utf-8")
manager = (ROOT / "BMWLightStudio/LightCommandManager.swift").read_text(encoding="utf-8")


def parse_catalog(section: str):
    match = re.search(
        rf"static let {section}: \\[LightFunction\\] = \\[(.*?)^    \\]",
        models,
        re.MULTILINE | re.DOTALL,
    )
    if not match:
        raise AssertionError(f"Catalog section '{section}' was not found")
    return re.findall(
        r'\\.init\\(id: "([^"]+)", title: "([^"]+)", subtitle:',
        match.group(1),
    )


front = parse_catalog("front")
rear = parse_catalog("rear")

assert len(front) == 11, f"Expected 11 front functions, found {len(front)}"
assert len(rear) == 9, f"Expected 9 rear functions, found {len(rear)}"

all_items = front + rear
ids = [item_id for item_id, _ in all_items]
titles = [title for _, title in all_items]

assert all(ids), "A light function has an empty identifier"
assert len(ids) == len(set(ids)), "Light function identifiers must be globally unique"
assert all(titles), "A light function has an empty title"
assert len(titles) == len(set(titles)), "Light function titles must be globally unique"

assert re.search(
    r"func canControl\\([^)]*\\) -> Bool \\{\\s*(?:return\\s+)?frmVerified && commandsVerified",
    manager,
), "UI controls must require both FRM and command verification"

assert re.search(
    r"guard frmVerified && commandsVerified else",
    manager,
), "setEnabled must enforce both safety gates"

assert "commandsVerified = true" not in manager, (
    "Command verification must not be enabled without a verified implementation"
)

print("PASS: 11 front + 9 rear light functions")
print("PASS: all 20 identifiers and titles are unique")
print("PASS: real light controls require both FRM and command verification")
print("PASS: command verification remains locked")
