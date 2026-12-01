#!/usr/bin/env python3
"""Generate one wallet's Donut Duel build prompt from the template.

Only identity/anchor/path/variant tokens are replaced; task content is untouched.
Never prints keys. Usage:
  gen-donut-prompt.py --template prompts/donut-template.txt \
    --anchor <40-hex> --round <n> --wallet-n 2860 \
    --staging <dir> --variant V0188 --topping1 "strawberry jam" \
    --topping2 "blueberry jam" --yeast-g 12 --sugar-g 100 --eggs 2 \
    --milk-ml 500 --butter-g 80 --salt-g 18 --proof1-min 60 \
    --proof2-min 40 --fry-temp-c 170 --fry-secs 75 \
    --tip1 "..." --tip2 "..." --tip3 "..." --out <file>
"""
import argparse

p = argparse.ArgumentParser()
p.add_argument("--template", required=True)
p.add_argument("--anchor", required=True)
p.add_argument("--round", required=True)
p.add_argument("--wallet-n", required=True)
p.add_argument("--staging", required=True)
p.add_argument("--variant", required=True)
p.add_argument("--topping1", required=True)
p.add_argument("--topping2", required=True)
p.add_argument("--yeast-g", required=True)
p.add_argument("--sugar-g", required=True)
p.add_argument("--eggs", required=True)
p.add_argument("--milk-ml", required=True)
p.add_argument("--butter-g", required=True)
p.add_argument("--salt-g", required=True)
p.add_argument("--proof1-min", required=True)
p.add_argument("--proof2-min", required=True)
p.add_argument("--fry-temp-c", required=True)
p.add_argument("--fry-secs", required=True)
p.add_argument("--tip1", required=True)
p.add_argument("--tip2", required=True)
p.add_argument("--tip3", required=True)
p.add_argument("--out", required=True)
a = p.parse_args()

text = open(a.template, encoding="utf-8").read()
tokens = [
    ("__ANCHOR__", a.anchor),
    ("__ROUND__", a.round),
    ("__STAGING_DIR__", a.staging),
    ("__VARIANT__", a.variant),
    ("__TOPPING1__", a.topping1),
    ("__TOPPING2__", a.topping2),
    ("__YEAST_G__", a.yeast_g),
    ("__SUGAR_G__", a.sugar_g),
    ("__EGGS__", a.eggs),
    ("__MILK_ML__", a.milk_ml),
    ("__BUTTER_G__", a.butter_g),
    ("__SALT_G__", a.salt_g),
    ("__PROOF1_MIN__", a.proof1_min),
    ("__PROOF2_MIN__", a.proof2_min),
    ("__FRY_TEMP_C__", a.fry_temp_c),
    ("__FRY_SECS__", a.fry_secs),
    ("__TIP1__", a.tip1),
    ("__TIP2__", a.tip2),
    ("__TIP3__", a.tip3),
]
for token, value in tokens:
    assert token in text, f"template missing token {token}"
    text = text.replace(token, value)
for token, _ in tokens:
    assert token not in text, f"unreplaced token {token}"
open(a.out, "w", encoding="utf-8").write(text)
print(f"OK prompt {a.out} wallet={a.wallet_n} variant={a.variant} anchor={a.anchor[:12]}... round={a.round}")
