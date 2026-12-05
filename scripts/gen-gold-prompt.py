#!/usr/bin/env python3
"""Generate one wallet's Gold batch 1 build prompt from the gold template.

Entry text comes from prompts/gold-data.json (written by the coordinator,
length-checked against the competition's hard gate: 1-140 characters,
single line, starts with Gold, or Bitcoin,). Only identity/anchor/path/
entry tokens are replaced; task content is untouched. Never prints keys.
Usage:
  gen-gold-prompt.py --template prompts/gold-template.txt \
    --data prompts/gold-data.json --bounty gold --wallet-n 13859 \
    --anchor <40-hex> --round <n> --staging <dir> --out <file>
"""
import argparse
import json

p = argparse.ArgumentParser()
p.add_argument("--template", required=True)
p.add_argument("--data", required=True)
p.add_argument("--bounty", required=True, choices=["gold"])
p.add_argument("--wallet-n", required=True)
p.add_argument("--anchor", required=True)
p.add_argument("--round", required=True)
p.add_argument("--staging", required=True)
p.add_argument("--out", required=True)
a = p.parse_args()

data = json.load(open(a.data, encoding="utf-8"))
entry = data[a.bounty][a.wallet_n]
limits = {"gold": 140}
assert 1 <= len(entry) <= limits[a.bounty], f"entry {len(entry)} chars exceeds {a.bounty} gate {limits[a.bounty]}"
assert entry == entry.strip(), "entry has leading/trailing whitespace"
assert "\n" not in entry, "entry must be a single line"
assert entry.startswith("Gold,") or entry.startswith("Bitcoin,"), "entry must name its pick"

text = open(a.template, encoding="utf-8").read()
tokens = [
    ("__ANCHOR__", a.anchor),
    ("__ROUND__", a.round),
    ("__STAGING_DIR__", a.staging),
    ("__ENTRY__", entry),
]
for token, value in tokens:
    assert token in text, f"template missing token {token}"
    text = text.replace(token, value)
for token, _ in tokens:
    assert token not in text, f"unreplaced token {token}"
open(a.out, "w", encoding="utf-8").write(text)
print(f"OK prompt {a.out} wallet={a.wallet_n} bounty={a.bounty} entry_chars={len(entry)} anchor={a.anchor[:12]}... round={a.round}")
