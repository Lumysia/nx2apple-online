#!/bin/bash
# Runs one build script on this Mac, one at a time: the build environment first, then a lock (NXO_LOCK, default
# /tmp/nxo-build.lock) that names its owner's pid; a lock whose process is gone is taken over.
#   fork/local/run-locked.sh <script> <log>
S=$1 LOG=$2 LOCK=${NXO_LOCK:-/tmp/nxo-build.lock}
[ -n "$S" ] && [ -n "$LOG" ] || { echo "usage: run-locked.sh <script> <log>" >&2; exit 2; }
source "$(cd "$(dirname "$0")" && pwd)/build-env.sh" >> "$LOG" 2>&1 || exit 3
while ! mkdir "$LOCK" 2> /dev/null; do
    owner=$(cat "$LOCK/pid" 2> /dev/null)
    if [ -n "$owner" ] && ! kill -0 "$owner" 2> /dev/null; then rm -rf "$LOCK"; continue; fi
    echo "run-locked: waiting for the build of pid ${owner:-?} ($(cat "$LOCK/script" 2> /dev/null))" >> "$LOG"
    sleep 60
done
echo $$ > "$LOCK/pid"; echo "$S" > "$LOCK/script"
trap 'rm -rf "$LOCK"' EXIT
bash "$S"
