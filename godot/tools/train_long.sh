#!/usr/bin/env bash
# Long training of the AI's network (Bot / AI switch → AI), in parallel on every CPU core and resumable.
#
# Works in chunks: each chunk runs WORKERS copies of the game (tools/train_nn.gd, one per core) for CHUNK rounds
# in total, continuing from the last checkpoint; the copies average their weights every 100 rounds. After every
# chunk the network is evaluated with learning off (EVAL rounds against each rival, the AI's own reflexes) and the
# best one so far is kept (250 rounds per rival by default: with fewer, a 1-2 % gain is just noise). Stops at TARGET rounds or when the file $DIR/STOP appears; run it again to resume.
#
#   GODOT=/path/to/godot TARGET=4000000 CHUNK=100000 tools/train_long.sh
#   cp train_run/best.json ai/net.json        # ship the best network
#
# The rivals vary every round (tools/train_nn.gd vary): random player characters, the hand-written bot at a
# random level, older copies of the network; the network itself plays with different reflexes round to round.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
TARGET="${TARGET:-4000000}"
CHUNK="${CHUNK:-100000}"
WORKERS="${WORKERS:-$(nproc 2>/dev/null || sysctl -n hw.ncpu)}"
DIR="${DIR:-train_run}"
EVAL="${EVAL:-250}"
mkdir -p "$DIR/sync" "$DIR/log"
DIR="$(cd "$DIR" && pwd)"

meta() { python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['meta'].get(sys.argv[2], 0))" "$1" "$2"; }
score() { python3 -c "import json,sys; d=json.load(open(sys.argv[1]))['net']; print(round(sum(v['win'] for v in d.values())/len(d), 4))" "$1"; }
evaluate() {   # evaluate <network> <report>
  "$GODOT" --headless --path . -s tools/train_nn.gd -- eval_only eval="$EVAL" diff=2 fast start_from="$1" report="$2" > "$DIR/log/eval.log" 2>&1
}

if [[ ! -f "$DIR/ckpt.json" ]]; then
  cp ai/net.json "$DIR/ckpt.json"
  evaluate "$DIR/ckpt.json" "$DIR/eval_start.json"
  cp "$DIR/ckpt.json" "$DIR/best.json"
  score "$DIR/eval_start.json" > "$DIR/best_score.txt"
  echo "start: $(meta "$DIR/ckpt.json" rounds) rounds, score $(cat "$DIR/best_score.txt")" | tee -a "$DIR/progress.txt"
fi

while true; do
  done_r=$(meta "$DIR/ckpt.json" rounds)
  if (( done_r >= TARGET )) || [[ -f "$DIR/STOP" ]]; then break; fi
  n=$(( TARGET - done_r < CHUNK ? TARGET - done_r : CHUNK ))
  n=$(( n / WORKERS * WORKERS ))
  (( n > 0 )) || break
  rm -f "$DIR"/sync/*
  seed=$(( done_r / 1000 + 11 ))
  # the learning rate goes down as training goes on: big steps early, fine tuning later
  lr=$(python3 -c "import sys; print(round(0.002 / (1 + int(sys.argv[1]) / 50000) ** 0.5, 6))" "$done_r")
  common=(rounds="$n" workers="$WORKERS" sync="$DIR/sync" sync_every=100 diff=2 train_diff=1 vary fast level=ai
    start_from="$DIR/ckpt.json" prev_rounds="$done_r" seed="$seed" lr="$lr")
  t0=$(date +%s)
  for (( k = 1; k < WORKERS; k++ )); do
    "$GODOT" --headless --path . -s tools/train_nn.gd -- "${common[@]}" worker=$k out="$DIR/w$k.json" > "$DIR/log/w$k.log" 2>&1 &
  done
  "$GODOT" --headless --path . -s tools/train_nn.gd -- "${common[@]}" worker=0 out="$DIR/next.json" > "$DIR/log/w0.log" 2>&1
  wait
  grep -q "TRAIN DONE" "$DIR/log/w0.log" || { echo "chunk failed, see $DIR/log/w0.log" >&2; exit 1; }
  mv "$DIR/next.json" "$DIR/ckpt.json"
  r=$(meta "$DIR/ckpt.json" rounds)
  evaluate "$DIR/ckpt.json" "$DIR/eval_$r.json"
  s=$(score "$DIR/eval_$r.json")
  best=$(cat "$DIR/best_score.txt")
  mark=""
  if python3 -c "import sys; sys.exit(0 if float(sys.argv[1]) > float(sys.argv[2]) else 1)" "$s" "$best"; then
    cp "$DIR/ckpt.json" "$DIR/best.json"; echo "$s" > "$DIR/best_score.txt"; mark=" (best)"
  fi
  echo "$(date '+%F %T')  $r rounds  score $s$mark  lr $lr  chunk $(( $(date +%s) - t0 ))s" | tee -a "$DIR/progress.txt"
done
echo "done: $(meta "$DIR/ckpt.json" rounds) rounds, best score $(cat "$DIR/best_score.txt") → $DIR/best.json"
