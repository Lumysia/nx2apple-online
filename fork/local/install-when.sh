#!/bin/bash
# The install gate when it can run: after the named PRs are on origin/main (if any), when no game is running, under the
# build lock. Detach it; its log starts with "<marker>: HH:MM ...", and the install ends with
# "local-build: installed as ..." (success) or EXIT without it.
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
step=$(mktemp -t install-when)
printf 'cd %q && bash fork/local/local-build.sh 2>&1 | grep -E "^local-build|error|fatal|gate" | tail -30\necho EXIT\n' "$root" > "$step"
NXO_LOCK_PRIORITY=install bash "$here/run-locked.sh" "$step" "$log"
rm -f "$step"
