#!/usr/bin/env bash
# run-jokes.sh — one make.fun Jokes batch 1 build inside a GitHub Actions runner.
# Jokes batch 1: 20 wallets (W13879-W13904, registered 4 Dec 2026) x 1 bounty
# (Viral AI One-Line Jokes), Codex/Xingchi ONLY. Adapted from run-wave5.sh (same
# pipeline: archive decrypt, kit init, Codex build, rollout by anchor,
# finish, results branch) with these Jokes differences:
#  - Bundle/check/submit use the Jokes competition kit itself, fresh
#    download = level 127 (> 22, so no transcripts_run_record rejection).
#    The Slogan-kit workaround (Wave 5) is NOT needed here because the
#    jokes kit is current. Init also uses the Jokes CLI with --competition
#    <slug>.
#  - No --prompt-origin scheduled (no muse.db in Actions; the Donut/News23
#    Actions runs submit fine without it). Bundle uses --instructions none
#    (the runner has no instruction files, proven by run 44827086802).
#  - Check should exit 0 (jokes closes 8 Dec, still open). The finish
#    script still allows the old 14/1/6 sole-competition_open shape as a
#    fallback; any other fail (thinking_*) is a real failure.
#  - Entry text comes from prompts/jokes-data.json (coordinator-written,
#    gate-checked: jokes <=280 chars, single line).
#    Local batch 3 Bitcoin entries (330-415 chars) exceed the 280 gate and
#    will likely score Valid 0 — this batch stays inside the gate.
# Env (from workflow): WALLET_N, WALLET_ADDR, BOUNTY, REFERRAL.
# Secrets (env, never printed): XINGCHI_API_KEY + XINGCHI_API_KEY_1..36
# (37 keys), ARCHIVE_PASSPHRASE.
# Exits 0 only when the submit returns a claim code AF-... and the result
# JSON is written to work/result.json. On any failure writes
# work/result-failed.json (status not-submitted), pushes that record to the
# `results` branch so a failed wallet is NEVER mistaken for done, and
# exits 1 (artifacts still upload). Only Ariel's per-account STOPs (W545,
# W591) are terminal.
set -u
ROOT="${GITHUB_WORKSPACE:-$PWD}"
WORK="$ROOT/work"
N="${WALLET_N:?}"; ADDR="${WALLET_ADDR:?}"; REF="${REFERRAL:-}"; BOUNTY="${BOUNTY:?}"
case "$BOUNTY" in
  jokes)
    COMP="u-noble-puffin-96-viral-ai-one-line-jokes-1d557fee"
    TITLE="Viral AI One-Line Jokes"
    SUFFIX="jokes" ;;
  *) echo "unknown BOUNTY: $BOUNTY (want jokes)" >&2; exit 2 ;;
esac
# Jokes kit (fresh download level 127) for init+bundle+check+submit.
KIT_URL="https://make.fun/c/u-noble-puffin-96-viral-ai-one-line-jokes-1d557fee/kit"
mkdir -p "$WORK/creds" "$WORK/results"
BUILD_LOG="$WORK/build.log"; : > "$BUILD_LOG"
LANES_TRIED=""
say() { echo "[$(date -u +%FT%TZ)] $*" | tee -a "$BUILD_LOG"; }
# push_results "<commit-msg>" — push $WORK/results/* to the `results`
# branch from a throwaway clone (never touch the main worktree: it holds
# work/, the entry repo and the decrypted credentials). Best-effort: never
# fails the caller.
push_results() {
  local msg="$1" clone="$WORK/results-clone"
  git config --global user.name "makefun-actions" || true
  git config --global user.email "makefun-actions@local" || true
  rm -rf "$clone"
  if [ -n "${GITHUB_TOKEN:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ]; then
    git clone --quiet "https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" "$clone" >>"$BUILD_LOG" 2>&1 || true
  fi
  if [ -d "$clone/.git" ]; then
    ( cd "$clone" && (git checkout -B results origin/results 2>/dev/null || git checkout --orphan results) \
      && mkdir -p results && cp "$WORK/results/"* results/ 2>/dev/null \
      && git add results && git commit -m "$msg" >>"$BUILD_LOG" 2>&1 \
      && ( for _try in 1 2 3; do git push origin results >>"$BUILD_LOG" 2>&1 && break; sleep 10; git fetch origin results >>"$BUILD_LOG" 2>&1 && git rebase origin/results >>"$BUILD_LOG" 2>&1 || git rebase --abort >>"$BUILD_LOG" 2>&1; done; git push origin results >>"$BUILD_LOG" 2>&1 ) && echo PUSHED || echo PUSH_FAILED ) > "$WORK/push-results.out" 2>&1
    if grep -q PUSHED "$WORK/push-results.out"; then say "results branch pushed"; else say "WARNING: results branch push failed — import from the uploaded artifact instead"; fi
  else
    say "WARNING: no GitHub remote available — import from the uploaded artifact instead"
  fi
  rm -rf "$clone"
}
fail() { say "FAIL: $*";
  python3 -c "import json; json.dump({'wallet':$N,'competition':'$COMP','bounty':'$BOUNTY','status':'not-submitted','submitted':False,'step':'$1','error':'''$2''','lanes_tried':'''${LANES_TRIED:-}''','at':'$(date -u +%FT%TZ)'}, open('$WORK/result-failed.json','w'), indent=2)"
  [ -f "$WORK/results/wallet-$N-$SUFFIX.json" ] || cp "$WORK/result-failed.json" "$WORK/results/wallet-$N-$SUFFIX.json" 2>/dev/null || true
  push_results "wallet-$N $COMP NOT-SUBMITTED ($1)"
  exit 1; }
# Ariel STOP per-account: W545 and W591 must NEVER be built or submitted.
if [ "$N" = "545" ] || [ "$N" = "591" ]; then
  say "STOP: wallet $N stopped per Ariel's order — refusing to build"
  LANES_TRIED="none (stopped per-account)"
  fail "stopped-per-account" "STOP per-akun Ariel (W545/W591) — jangan pernah dibangun/disubmit"
fi
# 0. Pick one of 37 Xingchi keys by wallet number (1 key per lane at
#    20-way parallelism). Slot 0 = base secret XINGCHI_API_KEY;
#    slots 1..36 = XINGCHI_API_KEY_1..36. Only the slot NUMBER is logged.
KEY_IDX=$(( (N - 1) % 37 ))
if [ "$KEY_IDX" -eq 0 ]; then
  KEY_NAME="XINGCHI_API_KEY (base)"
else
  KEY_NAME="XINGCHI_API_KEY_$KEY_IDX"
  KEY_VAR="XINGCHI_API_KEY_${KEY_IDX}"
  XINGCHI_API_KEY="${!KEY_VAR:-}"
fi
export XINGCHI_API_KEY
[ -n "${XINGCHI_API_KEY:-}" ] || fail "setup" "no Xingchi key: slot $KEY_IDX ($KEY_NAME) empty"
say "using Xingchi key slot $KEY_IDX ($KEY_NAME, wallet $N, bounty $BOUNTY)"
[ -n "${ARCHIVE_PASSPHRASE:-}" ] || fail "setup" "ARCHIVE_PASSPHRASE secret missing"

# 1. Decrypt per-account credentials archive (ciphertext is committed to the
#    private repo; the passphrase lives only in a GitHub Secret).
say "decrypting credentials archive"
printf '%s' "$ARCHIVE_PASSPHRASE" | gpg --batch --yes --quiet --passphrase-fd 0 \
  --output "$WORK/creds.tar.gz" --decrypt "$ROOT/credentials.tar.gz.gpg" \
  || fail "decrypt" "gpg decrypt of credentials.tar.gz.gpg failed"
tar xzf "$WORK/creds.tar.gz" -C "$WORK/creds" || fail "decrypt" "tar extract failed"
rm -f "$WORK/creds.tar.gz"
KP="$WORK/creds/keypair-wallet-$N.json"
chmod 600 "$KP" "$WORK/creds/"*.json 2>/dev/null || true
[ -f "$KP" ] || fail "decrypt" "keypair-wallet-$N.json not in archive"
CREDS="$WORK/creds/credentials-wallet-$N.json"
export MAKEFUN_CREDENTIALS="$CREDS"

# 2. Codex via npm (same version as the VM: 0.170.0) + Xingchi profile.
say "installing codex 0.170.0"
mkdir -p "$WORK/codex-npm" "$HOME/.codex"
cat > "$HOME/.codex/xingchi.config.toml" <<'EOF'
model = "gpt-6.1-sol"
model_provider = "xingchi"

[model_providers.xingchi]
name = "xingchi"
base_url = "https://api.xingchiapi.com/v1"
wire_api = "responses"
env_key = "XINGCHI_API_KEY"
EOF
cd "$WORK/codex-npm" && npm install --no-save @openai/codex@0.170.0 >>"$BUILD_LOG" 2>&1 \
  || fail "codex-install" "npm install @openai/codex@0.170.0 failed"
CODEX="$WORK/codex-npm/node_modules/@openai/codex-linux-x64/vendor/x86_64-unknown-linux-musl/bin/codex"
[ -x "$CODEX" ] || fail "codex-install" "codex binary not found after npm install"
export XINGCHI_API_KEY

# 3. Fresh Jokes kit (level 127, verified 5 Dec 23:2x WIB). The CLI
#    reports its level; fresh download is 127, well above 22.
say "downloading Jokes kit $KIT_URL"
mkdir -p "$WORK/kit-dl" && curl -sSL "$KIT_URL" | tar xz -C "$WORK/kit-dl" \
  || fail "kit" "Jokes kit download failed"
KIT="$(dirname "$(dirname "$(find "$WORK/kit-dl" -name makefun.mjs -path "*cli*" -print -quit)")")"
[ -n "$KIT" ] && [ -f "$KIT/cli/makefun.mjs" ] || fail "kit" "Jokes kit cli/makefun.mjs not found in download"
CLI="$KIT/cli/makefun.mjs"
say "kit ready: $KIT ($("$CLI" --version 2>/dev/null | head -1))"

# 4. Register the account if it has no API credentials yet.
#    (Batch 5 accounts are already registered; this branch is a safety net.)
NEW_CREDS=""
if [ ! -f "$CREDS" ]; then
  [ -n "$REF" ] || fail "register" "no credentials in archive and no referral code given"
  say "registering wallet $N with referral $REF"
  node "$CLI" register --keypair "$KP" --ref "$REF" --json > "$WORK/register-w$N.out" 2> "$WORK/register-w$N.err" \
    || { cat "$WORK/register-w$N.err" >> "$BUILD_LOG" 2>/dev/null; fail "register" "makefun register failed (see register-w$N.err artifact)"; }
  [ -f "$CREDS" ] || fail "register" "register exited 0 but no credentials file was written"
  chmod 600 "$CREDS"
  NEW_CREDS=1
  say "registered (handle in register output)"
  python3 - "$WORK/register-w$N.out" "$WORK/handle.txt" <<'PY' 2>/dev/null || true
import json, re, sys
def find(o):
    if isinstance(o, dict):
        if "handle" in o: return o["handle"]
        for v in o.values():
            r = find(v)
            if r: return r
    if isinstance(o, list):
        for v in o:
            r = find(v)
            if r: return r
    return None
try:
    d = json.load(open(sys.argv[1])); h = find(d)
except Exception:
    h = None
if not h:
    m = re.search(r"@([A-Za-z0-9_-]+)", open(sys.argv[1]).read())
    h = "@" + m.group(1) if m else ""
open(sys.argv[2], "w").write(h or "")
PY
else
  say "credentials already in archive, skipping register"
fi

# 5. Kit init: creates the entry repo + anchor (drand round, repo_url bundle:<sha>).
#    MUST live OUTSIDE $GITHUB_WORKSPACE: makefun init refuses to start an
#    entry inside another repository. Use --keypair (the proven local form).
#    Init uses the Jokes CLI with --competition <target slug>.
REPO="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/entry-repo-w$N-$SUFFIX"
rm -rf "$REPO"
mkdir -p "$REPO"
say "kit init for wallet $ADDR (repo $REPO, competition $COMP)"
(cd "$REPO" && node "$CLI" init --competition "$COMP" --keypair "$KP" > "$WORK/init-w$N.log" 2>&1) \
  || { cat "$WORK/init-w$N.log" >> "$BUILD_LOG" 2>/dev/null; fail "init" "makefun init failed (see init-w$N.log artifact)"; }
ANCHOR_LINE="$(grep -oE 'makefun anchor [0-9a-f]{40} round [0-9]+' "$WORK/init-w$N.log" | head -1)"
[ -n "$ANCHOR_LINE" ] || fail "init" "no anchor line in init output"
ANCHOR="$(echo "$ANCHOR_LINE" | awk '{print $3}')"; ROUND="$(echo "$ANCHOR_LINE" | awk '{print $5}')"
say "anchor $ANCHOR round $ROUND"

# 6. Prompt from template + Codex build ONLY (watchdog: kill after 10 min
#    idle). Codex is the ONLY lane here: it wins when it exits 0 AND main.py
#    exists in the staging dir AND its rollout transcript is collectable
#    (by anchor). No HMS/DotAi fallback in this workflow.
LANE=""; LANE_MODEL=""; OPENCODE_DIR="$HOME/.local/share/opencode"
STAGE="$WORK/wallet-$N-$SUFFIX"
mkdir -p "$STAGE"
python3 "$ROOT/scripts/gen-jokes-prompt.py" --template "$ROOT/prompts/jokes-template.txt" \
  --data "$ROOT/prompts/jokes-data.json" --bounty "$BOUNTY" --wallet-n "$N" \
  --anchor "$ANCHOR" --round "$ROUND" --staging "$STAGE" \
  --out "$WORK/prompt-w$N-$SUFFIX.txt" || fail "prompt" "gen-wave5-prompt failed"
PROMPT="$(cat "$WORK/prompt-w$N-$SUFFIX.txt")"
LANES_TRIED="codex"
say "codex build started (watchdog 10 min idle, 60 min max)"
cd "$WORK"
RUN_LOG="$WORK/codex-run.log"; : > "$RUN_LOG"
"$CODEX" exec --profile xingchi --sandbox workspace-write --skip-git-repo-check "$PROMPT" \
  < /dev/null >> "$RUN_LOG" 2>&1 &
CODEX_PID=$!
IDLE=0; ELAPSED=0; LAST_SIZE=0
while kill -0 "$CODEX_PID" 2>/dev/null; do
  sleep 30; ELAPSED=$((ELAPSED+30))
  SIZE="$(stat -c %s "$RUN_LOG" 2>/dev/null || echo 0)"
  if [ "$SIZE" = "$LAST_SIZE" ]; then IDLE=$((IDLE+30)); else IDLE=0; LAST_SIZE="$SIZE"; fi
  if [ "$IDLE" -ge 600 ]; then say "WATCHDOG: no output for 600s, killing codex"; kill -TERM "$CODEX_PID" 2>/dev/null; sleep 5; kill -KILL "$CODEX_PID" 2>/dev/null; break; fi
  if [ "$ELAPSED" -ge 3600 ]; then say "TIMEOUT: 60 min, killing codex"; kill -KILL "$CODEX_PID" 2>/dev/null; break; fi
done
wait "$CODEX_PID" 2>/dev/null && EC=0 || EC=$?
say "codex build exit $EC"
[ "$EC" -eq 0 ] || say "lane 1 (codex) FAILED exit $EC (see codex-run.log artifact) — no fallback lane in this workflow"
# Defensive salvage: if the sandbox diverted the files to the codex-npm
# working dir, adopt the Codex-built files from there.
if [ ! -s "$STAGE/main.py" ] && [ -s "$WORK/codex-npm/wallet-$N-$SUFFIX/main.py" ]; then
  say "salvage: adopting Codex-built files from codex-npm workdir"
  cp "$WORK/codex-npm/wallet-$N-$SUFFIX/main.py" "$WORK/codex-npm/wallet-$N-$SUFFIX/README.md" "$STAGE/" 2>/dev/null || true
fi
if [ ! -s "$STAGE/main.py" ]; then say "lane 1 (codex) produced no main.py — failing (no fallback lane)"; fi

# 7. Rollout session by ANCHOR (never newest-by-mtime: parallel jobs share
#    HOME). Codex 0.170.0 stores sessions at
#    ~/.codex/sessions/<yyyy>/<mm>/<dd>/ rollout-*.jsonl.
ROLLOUT=""
if [ -s "$STAGE/main.py" ]; then
  ROLLOUT="$(grep -l "$ANCHOR" "$HOME"/.codex/sessions/20*/*/*/rollout-*.jsonl 2>/dev/null | xargs -r ls -t 2>/dev/null | head -1)"
  case "$ROLLOUT" in
    */.codex/sessions/*/rollout-*.jsonl) ;;
    *) say "lane 1 (codex) rollout not found (glob found: ${ROLLOUT:-none}) — failing"; ROLLOUT="" ;;
  esac
  if [ -n "$ROLLOUT" ] && [ -f "$ROLLOUT" ] && grep -q "$ANCHOR" "$ROLLOUT"; then
    LANE="codex"; LANE_MODEL="xingchi/gpt-6.1-sol"; say "lane 1 (codex) WON rollout $ROLLOUT"
  elif [ -n "$ROLLOUT" ]; then
    say "lane 1 (codex) rollout anchor mismatch — failing"; ROLLOUT=""
  fi
fi

[ -n "$LANE" ] || fail "build" "codex lane failed (Xingchi error / no main.py / no rollout) — no HMS/DotAi fallback in this workflow; see build.log"
say "winning lane: $LANE model $LANE_MODEL"

# 8. Validate + commit + bundle + check + submit (finish-wave5-actions.sh).
say "finish: validate/bundle/check/submit"
export WORK REPO STAGE KIT CLI KP LANE LANE_MODEL OPENCODE_DIR BOUNTY COMP SUFFIX
bash "$ROOT/scripts/finish-jokes-actions.sh" "$N" "$TITLE" "$BUILD_LOG" "$ROLLOUT" "" "$LANE" "$OPENCODE_DIR" \
  || fail "submit" "finish step failed (see finish-w$N-$SUFFIX.log artifact)"
SUBOUT="$WORK/submit-w$N-$SUFFIX.out"
CLAIM="$(grep -o -m1 'AF-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}-[A-Z0-9]\{5\}' "$SUBOUT" || true)"
[ -n "$CLAIM" ] || fail "submit" "submit exited 0 but no AF- claim code in output"
say "SUBMIT OK claim=$CLAIM"

# 9. Result JSON for sync-back to the VM (pushed to the `results` branch).
python3 - "$N" "$COMP" "$CLAIM" "$SUBOUT" "$WORK/result.json" "$WORK/handle.txt" <<'PY'
import json, os, sys
n, comp, claim, subout, dest, handle_file = sys.argv[1:7]
d = json.load(open(subout))
r = d.get("receipt", {}) or {}
handle = ""
try: handle = open(handle_file).read().strip()
except Exception: pass
json.dump({
    "wallet": int(n), "competition": comp, "bounty": os.environ.get("BOUNTY", ""),
    "status": "server-verified",
    "lane": os.environ.get("LANE", "codex"), "lane_model": os.environ.get("LANE_MODEL", ""),
    "handle": handle or None,
    "claim_code": claim, "submission_id": d.get("submission_id"),
    "title": d.get("title"), "payout_wallet": d.get("payout_wallet"),
    "server_time": r.get("server_time"), "repo": r.get("repo"),
    "commit": r.get("commit"), "bundle_sha256": r.get("bundle_sha256"),
    "run": {"runner": "github-actions", "kit": "jokes-kit-fresh-download-level-127"},
}, open(dest, "w"), indent=2)
print("result.json written")
PY
cp "$WORK/result.json" "$WORK/results/wallet-$N-$SUFFIX.json"
# If this run registered the account, return the new credentials encrypted
# (same passphrase) so the VM can adopt them — never plaintext in git.
if [ -n "$NEW_CREDS" ]; then
  printf '%s' "$ARCHIVE_PASSPHRASE" | gpg --batch --yes --quiet --passphrase-fd 0 \
    --symmetric --cipher-algo AES256 --output "$WORK/results/credentials-wallet-$N.json.gpg" "$CREDS" \
    || fail "sync" "encrypting returned credentials failed"
  say "new credentials encrypted for sync-back"
fi
push_results "wallet-$N $COMP $CLAIM"
say "DONE wallet-$N claim=$CLAIM"
exit 0
