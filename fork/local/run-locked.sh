#!/bin/bash
# Runs one build script on this Mac, one at a time: the build environment first, then a lock (NXO_LOCK, default
# /tmp/nxo-build.lock) that names its owner's pid; a lock whose process is gone is taken over.
# An install (NXO_LOCK_PRIORITY=install) queues in <lock>.installs and takes the lock before any other caller, oldest first.
#   fork/local/run-locked.sh <script> <log>
S=$1 LOG=$2 LOCK=${NXO_LOCK:-/tmp/nxo-build.lock}
QUEUE="$LOCK.installs"
[ -n "$S" ] && [ -n "$LOG" ] || { echo "usage: run-locked.sh <script> <log>" >&2; exit 2; }
source "$(cd "$(dirname "$0")" && pwd)/build-env.sh" >> "$LOG" 2>&1 || exit 3

oldest_install() {
    local ticket
    for ticket in "$QUEUE"/*; do
        [ -e "$ticket" ] || return 0
        if kill -0 "${ticket##*-}" 2> /dev/null; then echo "$ticket"; return 0; fi
        rm -f "$ticket"
    done
}

ticket=
if [ "${NXO_LOCK_PRIORITY:-}" = install ]; then
    mkdir -p "$QUEUE"
    ticket="$QUEUE/$(date +%s)-$$"
    : > "$ticket"
    trap 'rm -f "$ticket"' EXIT
fi
waited=0
until ahead=$(oldest_install); [ "$ahead" = "$ticket" ] && mkdir "$LOCK" 2> /dev/null; do
    owner=$(cat "$LOCK/pid" 2> /dev/null)
    if [ -n "$owner" ] && ! kill -0 "$owner" 2> /dev/null; then rm -rf "$LOCK"; continue; fi
    if [ $((waited % 60)) = 0 ]; then
        echo "run-locked: waiting for the build of pid ${owner:-?} ($(cat "$LOCK/script" 2> /dev/null))${ahead:+, an install goes first}" >> "$LOG"
    fi
    sleep 3; waited=$((waited + 3))
done
echo $$ > "$LOCK/pid"; echo "$S" > "$LOCK/script"
rm -f "$ticket"
trap 'rm -rf "$LOCK"' EXIT
bash "$S"
