#!/bin/bash
# The install gate when it can run: after the named PRs are on origin/main (if any), when no game is running, the gate and the
# build under the build lock, then the install once the lock is free (waiting for a game to close or the launcher to quit holds
# up no one's build; a launcher busy building a game is asked again every 2 min for the waiter's hours). Detach it; its log starts with "<marker>: HH:MM ...", and the install ends with
# "local-build: installed as ..." (success) or EXIT without it.
# The iPhones and iPads follow when .local/settings.sh names how: NXO_DEVICE_BUILD builds their app from the Mac app just
# built, under the lock (NX2A_MAC_APP and NX2A_BUILD_RECORD name it), and NXO_DEVICE_INSTALL installs it once the Mac app is in.
#   fork/local/install-when.sh <marker> [--after <PR>]... [--log <file>] [--wait-hours <n>]
marker=${1:?usage: install-when.sh <marker> [--after <PR>]... [--log <file>] [--wait-hours <n>]}; shift
prs=() log=/tmp/lb.log hours=3
while [ $# -gt 0 ]; do
    case $1 in
        --after) prs+=("$2"); shift 2 ;;
        --log) log=$2; shift 2 ;;
        --wait-hours) hours=$2; shift 2 ;;
        *) echo "install-when: unknown argument $1" >&2; exit 2 ;;
    esac
done
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
settings="$root/.local/settings.sh"
: > "$log"
exec >> "$log" 2>&1
say() { echo "$marker: $(date +%H:%M) $*"; }
say "waiting for ${prs[*]:-nothing} on main, then no game, then the build lock"
end=$(( $(date +%s) + hours * 3600 ))
for pr in "${prs[@]}"; do
    until git -C "$root" fetch -q origin main 2> /dev/null; git -C "$root" log --oneline -200 origin/main | grep -q "(#$pr)"; do
        [ "$(date +%s)" -ge "$end" ] && { say "#$pr not on main after $hours h, no install"; echo EXIT; exit 1; }
        sleep 60
    done
    say "#$pr is on main"
done
told=
while pgrep -f '\.app/Contents/MacOS/(dmhost|nxnative)( |$)' > /dev/null; do
    [ -n "$told" ] || say "a game is running, the build starts when it closes"; told=1; sleep 60
done
say "gate of main $(git -C "$root" ls-remote origin refs/heads/main 2> /dev/null | cut -c1-8)"
step=$(mktemp -t install-when) built=$(mktemp -t install-when-built)
printf 'cd %q || exit 1\nbash fork/local/local-build.sh --build-only 2>&1 | grep -E "^local-build|error|fatal|gate" | tail -30\n' "$root" > "$step"
printf '[ "${PIPESTATUS[0]}" = 0 ] && echo ok > %q\n' "$built" >> "$step"
printf '[ -s %q ] && [ -f %q ] && . %q && [ -n "${NXO_DEVICE_BUILD:-}" ] && NX2A_MAC_APP=%q NX2A_BUILD_RECORD=%q bash -c "$NXO_DEVICE_BUILD" 2>&1 | tr "\\r" "\\n" | grep -E "FAILED|built the" | tail -3\n' \
    "$built" "$settings" "$settings" "$root/.local/app/NX2Apple.app" "$root/.local/app/build.json" >> "$step"
NXO_LOCK_PRIORITY=install bash "$here/run-locked.sh" "$step" "$log"
rm -f "$step"
if [ -s "$built" ]; then
    say "built, the build lock is free; installing once no game runs and the launcher quits"
    until=$(( $(date +%s) + hours * 3600 ))
    while :; do
        out=$(cd "$root" && bash fork/local/local-build.sh --install-built 2>&1 | grep -E "^local-build|error|fatal" | tail -30)
        echo "$out"
        echo "$out" | grep -qE "^local-build: the launcher (is building a game|did not quit)" || break
        [ "$(date +%s)" -ge "$until" ] && { say "the launcher stayed busy for $hours h, the build stays in .local/app"; break; }
        say "the launcher is busy, the install tries again in 2 min"
        sleep 120
    done
    [ -f "$settings" ] && . "$settings"
    if [ -n "${NXO_DEVICE_INSTALL:-}" ] && echo "$out" | grep -q "^local-build: installed as"; then
        say "the iPhones and iPads whose app is older, one at a time"
        (cd "$root" && bash -c "$NXO_DEVICE_INSTALL" 2>&1 | tr '\r' '\n' | grep -E "^[^ \[].*: " | tail -20)
    fi
fi
rm -f "$built"
echo EXIT
