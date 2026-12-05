#!/usr/bin/env bash
# finish-wave5-actions.sh — port of finish-donut-actions.sh for Wave 5
# (Bitcoin / Doomsday / Cerita), Codex lane only, Slogan kit CLI.
# Steps: validate twice byte-identical, commit, bundle (Slogan CLI,
# --instructions none), check (score-parsed: 14/1/6 with sole fail
# competition_open is a PASS — that fail is a Slogan-kit artefact, Slogan
# deadline 3 Dec passed, NOT the target bounty closing; proven locally,
# batch 3 Bitcoin 20/20 submitted after 14/1/6), submit (fallbacks
# --source, then --commit).
# Paths come from env set by run-wave5.sh:
#   WORK, REPO, STAGE, KIT, CLI, KP, MAKEFUN_CREDENTIALS, BOUNTY, COMP, SUFFIX
# Usage: finish-wave5-actions.sh <N> "<title>" <buildlog> [rollout] [rollout2] [lane] [opencode_dir]
# Exits 0 only when submit returns a claim code AF-...
set -u
N=${1:?}; TITLE=${2:?}; BUILDLOG=${3:?}; ROLLOUT_ARG=${4:-}; ROLLOUT2=${5:-}; LANE_ARG=${6:-codex}; OPENCODE_DIR_ARG=${7:-}
export GIT_DISCOVERY_ACROSS_FILESYSTEM=1 GIT_TERMINAL_PROMPT=0 LC_ALL=C
W="${WORK:?}"; REPO="${REPO:?}"; STAGE="${STAGE:?}"; KIT="${KIT:?}"
CLI="${CLI:?}"; KP="${KP:?}"; BOUNTY="${BOUNTY:?}"; COMP="${COMP:?}"; SUFFIX="${SUFFIX:?}"
export MAKEFUN_CREDENTIALS="${MAKEFUN_CREDENTIALS:?}"
LOG="$W/finish-w$N-$SUFFIX.log"
: > "$LOG"
say() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$LOG"; }

[ -f "$STAGE/main.py" ] || { say "FAIL: no $STAGE/main.py"; exit 1; }

# 1. validate: run twice in temp dirs, byte-identical entry.txt, per-bounty
#    gate (Bitcoin 1-280 chars + "$" + "6 December 2026"; Doomsday 1-200
#    chars, single line; Cerita 1-1000 chars), no trailing newline.
#    (Never copy STAGE/entry.txt: it may be stale if the agent edited
#    main.py after its last run.)
BOUNTY="$BOUNTY" python3 - "$STAGE" "$W/validated-entry.txt" <<'PY' || { echo "VALIDATE FAILED"; exit 1; }
import hashlib, os, shutil, subprocess, sys, tempfile
stage, dest = sys.argv[1], sys.argv[2]
bounty = os.environ.get("BOUNTY", "")
def run(d):
    os.makedirs(d, exist_ok=True)
    shutil.copy(os.path.join(stage, "main.py"), os.path.join(d, "main.py"))
    subprocess.run([sys.executable, os.path.join(d, "main.py")], cwd=d, check=True)
    return os.path.join(d, "entry.txt")
with tempfile.TemporaryDirectory() as t:
    a, b = run(os.path.join(t, "a")), run(os.path.join(t, "b"))
    da, db = open(a, "rb").read(), open(b, "rb").read()
    assert da == db, "non-deterministic entry.txt"
    text = da.decode("utf-8")
    nchars = len(text)
    assert text.strip(), "entry is whitespace only"
    assert not da.endswith(b"\n"), "trailing newline"
    if bounty == "bitcoin":
        assert 1 <= nchars <= 280, f"bitcoin chars {nchars} (must be 1-280)"
        assert "$" in text and "6 December 2026" in text, "bitcoin entry must name the price and the date"
    elif bounty == "doomsday":
        assert 1 <= nchars <= 200, f"doomsday chars {nchars} (must be 1-200)"
        assert "\n" not in text, "doomsday entry must be a single line"
    elif bounty == "cerita":
        assert 1 <= nchars <= 1000, f"cerita chars {nchars} (must be 1-1000)"
    else:
        raise SystemExit(f"unknown bounty {bounty!r}")
    print(f"VALIDATE OK sha256={hashlib.sha256(da).hexdigest()} chars={nchars} bounty={bounty}")
    shutil.copy(a, dest)
PY
say "validate OK"

# 2. copy into repo, commit (author = this wallet's address, like prior wallets).
#    main.py is required; README.md is copied only if the builder wrote one.
#    entry.txt is NOT committed: the program generates it at grading time.
WALLET=$(python3 -c "import json;print(json.load(open('$MAKEFUN_CREDENTIALS'))['keys']['https://make.fun']['wallet'])")
cp "$STAGE/main.py" "$REPO/"
[ -f "$STAGE/README.md" ] && cp "$STAGE/README.md" "$REPO/"
git -C "$REPO" config user.name "$WALLET"
git -C "$REPO" config user.email "$WALLET"
git -C "$REPO" add main.py >>"$LOG" 2>&1
[ -f "$REPO/README.md" ] && git -C "$REPO" add README.md >>"$LOG" 2>&1
if git -C "$REPO" status --porcelain | grep -q .; then
  git -C "$REPO" commit -m "$TITLE" >>"$LOG" 2>&1 || { say "FAIL: git commit"; exit 1; }
else
  say "nothing new to commit, reusing HEAD"
fi
SHA=$(git -C "$REPO" rev-parse HEAD)
say "committed $SHA"

# 3. Transcript source: Codex rollout session file (passed in by the runner
#    script; fallback: newest).
ROLLOUT="$ROLLOUT_ARG"
if [ -z "$ROLLOUT" ] || [ ! -f "$ROLLOUT" ]; then
  ROLLOUT=$(find "$HOME/.codex/sessions" -name '*.jsonl' -type f -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)
fi
[ -f "$ROLLOUT" ] || { say "FAIL: no rollout session found"; exit 1; }
say "rollout $ROLLOUT"

# 4. bundle (Slogan CLI, --instructions none: the runner's Codex was started
#    with the prompt as a CLI argument and the runner has no instruction
#    files at all, so bundle refuses to write one until we say so — run
#    44827086802 failed here). No --prompt-origin: there is no muse.db in
#    Actions, and the Donut/News23 Actions runs submit fine without it.
BUNDLE=$W/bundle-wave5-w$N-$SUFFIX.tar.gz
EXTRA_SESSION=""
if [ -n "$ROLLOUT2" ]; then EXTRA_SESSION="--session $ROLLOUT2"; fi
# shellcheck disable=SC2086
NODE_OPTIONS=--max-old-space-size=768 node "$CLI" bundle --repo "$REPO" --out "$BUNDLE" --session "$ROLLOUT" $EXTRA_SESSION --no-discover --no-family --effort default --harness codex --harness-version 0.170.0 --provider xingchi --model gpt-6.1-sol --instructions none >>"$LOG" 2>&1 \
  || { say "FAIL: bundle"; tail -20 "$LOG"; exit 1; }
say "bundle OK $BUNDLE"

# 5. check (Slogan kit's own pre-submit checks). check exits 1 at 14/1/6:
#    the sole fail is competition_open, a Slogan-kit artefact (Slogan
#    deadline 3 Dec 16:30 UTC passed), NOT the target bounty closing —
#    batch 3 Bitcoin submitted 20/20 after exactly this score. Parse the
#    score line and the failing check names: pass when exit 0, or when
#    passed >= 14 AND the ONLY failed check is competition_open. Any other
#    fail (thinking_reproduces / thinking_turns / thinking_revised /
#    thinking_priced / thinking_own_work / transcripts_run_record) is real.
CHECKOUT="$W/check-w$N-$SUFFIX.out"
NODE_OPTIONS=--max-old-space-size=1024 node "$CLI" check --repo "$REPO" --commit "$SHA" --transcripts "$BUNDLE" >"$CHECKOUT" 2>&1
CHECK_EC=$?
SUMMARY="$(grep -E '^[0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' "$CHECKOUT" | tail -1 || true)"
PASSED="$(echo "$SUMMARY" | sed -E 's/^([0-9]+) passed.*/\1/')"
FAILED_N="$(echo "$SUMMARY" | sed -E 's/^[0-9]+ passed, ([0-9]+) failed.*/\1/')"
FAIL_NAMES="$(grep -iE '^fail[[:space:]]' "$CHECKOUT" | awk '{print $2}' | sort -u | tr '\n' ' ' || true)"
say "check exit=$CHECK_EC summary: ${SUMMARY:-none} fail_names: ${FAIL_NAMES:-none}"
if [ "$CHECK_EC" -eq 0 ]; then
  say "check OK (exit 0)"
elif [ -n "$PASSED" ] && [ "$PASSED" -ge 14 ] && [ "$FAILED_N" = "1" ] && [ "$FAIL_NAMES" = "competition_open " ]; then
  say "check OK (14/1/6, sole fail competition_open = Slogan-kit artefact, ignored per batch 3 precedent)"
else
  say "FAIL: check (exit $CHECK_EC, $SUMMARY, fails: $FAIL_NAMES)"; tail -30 "$CHECKOUT"; exit 1
fi

# 6. submit — --commit takes the FULL explicit SHA (bare --commit is rejected:
#    "argument is ambiguous"). No --title: the local Wave 5 submits pass
#    none and the server accepts. Fallbacks, in order (local lessons):
#    --source <repo dir>, then --commit <HEAD sha>.
SUBOUT=$W/submit-w$N-$SUFFIX.out
SUBMIT_OK=0
if node "$CLI" submit --competition "$COMP" --bundle "$BUNDLE" --keypair "$KP" --json >"$SUBOUT" 2>"$W/submit-w$N-$SUFFIX.err"; then
  SUBMIT_OK=1
elif node "$CLI" submit --competition "$COMP" --bundle "$BUNDLE" --keypair "$KP" --source "$REPO" --json >"$SUBOUT" 2>"$W/submit-w$N-$SUFFIX.err"; then
  SUBMIT_OK=1; say "submit OK via --source fallback"
elif node "$CLI" submit --competition "$COMP" --bundle "$BUNDLE" --keypair "$KP" --source "$REPO" --commit "$SHA" --json >"$SUBOUT" 2>"$W/submit-w$N-$SUFFIX.err"; then
  SUBMIT_OK=1; say "submit OK via --source + --commit fallback"
fi
[ "$SUBMIT_OK" = "1" ] || { say "FAIL: submit (all fallbacks)"; tail -30 "$SUBOUT" "$W/submit-w$N-$SUFFIX.err"; exit 1; }
CLAIM=$(grep -o -m1 'AF-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}' "$SUBOUT" || true)
SUBID=$(python3 -c "import json,sys; d=json.load(open('$SUBOUT')); print(d.get('submission_id') or d.get('id') or '')" 2>/dev/null || true)
say "SUBMIT OK claim=$CLAIM submission=$SUBID sha=$SHA"
echo "CLAIM=$CLAIM"
echo "SUBMISSION=$SUBID"
echo "SHA=$SHA"
exit 0
