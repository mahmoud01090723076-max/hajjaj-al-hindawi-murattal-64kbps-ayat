#!/bin/bash
# Run one lane of surahs through the whole pipeline, sequentially, unattended.
#
#   setsid nohup bash run_lane.sh "002 003 004" /path/to/build > lane.log 2>&1 < /dev/null &
#
# Each surah: transcription (chunked when the audio is longer than 10 minutes),
# then the nine stages, then the duration gate. A surah that fails any stage or the
# gate is recorded as FAILED in the lane report and the lane moves on; nothing is
# uploaded from here.
#
# Env:
#   SRC     master directory (default: ./src)
#   TEXT    uthmani.json (default: ./scripts/uthmani.json)
#   BUILD   build directory (default: ./build)
#   SCRIPTS pipeline directory (default: ./scripts)
set -u

LANE_SURAHS=${1:-}
BUILD=${2:-${BUILD:-./build}}
SRC=${SRC:-./src}
TEXT=${TEXT:-./scripts/uthmani.json}
SCRIPTS=${SCRIPTS:-./scripts}
LONG_SECONDS=${LONG_SECONDS:-600}

if [ -z "$LANE_SURAHS" ]; then
  echo "usage: run_lane.sh \"002 003\" [build-dir]" >&2
  exit 2
fi
mkdir -p "$BUILD"
REPORT="$BUILD/lane-report.txt"
touch "$REPORT"

note() { echo "$(date -Iseconds) $*" | tee -a "$REPORT"; }

for raw in $LANE_SURAHS; do
  N=$(printf "%03d" $((10#$raw)))
  OUT="$BUILD/$N"
  mkdir -p "$OUT"
  if [ -f "$OUT/.done_silence" ]; then
    note "$N skip (already built)"
    continue
  fi
  src="$SRC/$N.mp3"
  if [ ! -f "$src" ]; then
    note "$N FAILED (master missing: $src)"
    continue
  fi
  dur=$(ffprobe -v 0 -show_entries format=duration -of csv=p=0 "$src" 2>/dev/null | cut -d. -f1)
  dur=${dur:-0}
  echo "=== $N ($dur s) $(date -Iseconds)" | tee -a "$REPORT"

  # 1) transcription: a single-shot align on a long surah runs out of memory
  if [ ! -f "$OUT/.done_align" ]; then
    if [ "$dur" -gt "$LONG_SECONDS" ]; then
      for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do
        python3 "$SCRIPTS/transcribe_long.py" --surah "$((10#$raw))" --audio "$SRC" \
                --text "$TEXT" --out "$OUT" --budget 3000 --no-watermark
        rc=$?
        [ $rc -eq 75 ] && continue          # cache still filling
        [ $rc -ne 0 ] && { note "$N FAILED (transcribe_long rc=$rc)"; break; }
        touch "$OUT/.done_align"
        break
      done
    else
      python3 "$SCRIPTS/align_surah.py" --surah "$((10#$raw))" --audio "$SRC" \
              --text "$TEXT" --out "$OUT" --no-watermark && touch "$OUT/.done_align"
    fi
  fi
  [ -f "$OUT/.done_align" ] || { note "$N FAILED (no transcript)"; continue; }

  # 2) the nine stages, in the only order that works
  ok=1
  run_stage() {
    local name="$1"; shift
    [ -f "$OUT/.done_$name" ] && return 0
    python3 "$@" || { note "$N FAILED ($name)"; ok=0; return 1; }
    touch "$OUT/.done_$name"
  }
  run_stage gap      "$SCRIPTS/gap_audit.py"     --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage loop     "$SCRIPTS/loop_fix.py"      --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage boundary "$SCRIPTS/boundary_fix.py"  --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage basmala  "$SCRIPTS/basmala_split.py" --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage madd     "$SCRIPTS/madd_pass.py"     --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage rt       "$SCRIPTS/round_trip_check.py" --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage tail     "$SCRIPTS/tail_trim.py"     --surah "$((10#$raw))" --audio "$SRC" --text "$TEXT" --out "$OUT" || continue
  run_stage silence  "$SCRIPTS/silence_trim.py"  --surah "$((10#$raw))" --audio "$SRC" --out "$OUT" || continue

  # 3) the gate: no surah leaves a lane without it
  if python3 "$SCRIPTS/duration_gate.py" --build "$BUILD" --surahs "$N" >> "$REPORT" 2>&1; then
    note "$N PASSED"
  else
    note "$N FAILED (duration gate)"
  fi
done

note "lane done"
