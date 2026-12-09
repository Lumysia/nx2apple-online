#!/bin/bash
# NX2Apple Online, local build and install on this Mac: the same app CI builds (tools/try-local), all output under <checkout>/.local.
#   fork/local/local-build.sh                  pull main, run the gate, build, install in /Applications and open it
#   fork/local/local-build.sh --no-pull        build the checkout as it is
#   fork/local/local-build.sh --install-built  no build: install the app already in .local/app (after a game held it back)
#   fork/local/local-build.sh --gate-only      run the gate and build the app, install nothing
#   fork/local/local-build.sh --build-only     run the gate and build the app into .local/app for a later --install-built
# Settings: fork/local/build-env.sh (and the untracked .local/settings.sh it reads). One build at a time: run it through
# fork/local/run-locked.sh, or fork/local/install-when.sh to wait for a PR and a closed game first.
# A build that finishes while a game runs waits for the game to close, then installs.
# It refuses to start while a game is running. It builds at full speed, one build at a time (mac-run.sh lock). Not a release: releases still go through CI.
set -euo pipefail
ROOT=${NXO_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}
L="$ROOT/.local"
# A pull may rewrite this file while it runs, and bash reads a script as it goes: run from a copy. An install runs outside the
# build lock, beside a build: it has a copy of its own.
if [ -z "${LOCAL_BUILD_COPY:-}" ]; then
    mkdir -p "$L"
    copy="$L/local-build.run.sh"
    case " $* " in *" --install-built "*) copy="$L/local-build.install.sh" ;; esac
    cp "$0" "$copy"
    LOCAL_BUILD_COPY=1 NXO_ROOT="$ROOT" exec bash "$copy" "$@"
fi
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
# Shared Cargo target with a size cap, lean debug info, and a free-space floor (build-env.sh).
source "$ROOT/fork/local/build-env.sh"
# Only the slices an install uses (no iOS simulator), for the gate and for try-local alike: a package already built from its pin is not built again.
export APPLE_PLATFORMS="macos ios"
# The app build stays on the internal disk: try-local builds its tools with make in the cache, and make breaks on a path with a space.
B="$L"
export NX2APPLE_TRY_LOCAL_CACHE="$B/cache"
# Temporary work stays on the internal disk: make resolves its real path, and Makefiles (zstd's) break on a path with a space.
export TMPDIR="$L/tmp/"
INSTALL_ONLY= NO_PULL= GATE_ONLY= BUILD_ONLY=
for arg in "$@"; do
    case $arg in
        --install-built) INSTALL_ONLY=1 ;;
        --no-pull) NO_PULL=1 ;;
        --gate-only) GATE_ONLY=1 ;;
        --build-only) BUILD_ONLY=1 ;;
        *) echo "local-build: unknown argument $arg" >&2; exit 2 ;;
    esac
done
if [ -z "$INSTALL_ONLY" ]; then rm -rf "$L/tmp"; fi
mkdir -p "$L/tmp" "$B/cache"

APP="/Applications/NX2Apple Online.app"

# Puts the built app in /Applications and opens it: after the game closes, unless the launcher is busy.
install_built() {
    while pgrep -f '\.app/Contents/MacOS/(dmhost|nxnative)( |$)' > /dev/null; do
        [ -n "${told:-}" ] || echo "local-build: a game is running, the build waits in $B/app and installs when the game closes"
        told=1; sleep 30
    done
    if pgrep -P "$(pgrep -f "/Applications/NX2Apple Online.app/Contents/MacOS/NSPortBuilder" | head -1)" > /dev/null 2>&1 \
        || { [ -z "${LOCAL_BUILD_IGNORE_QUEUE:-}" ] && /usr/bin/python3 - "$HOME/Library/Application Support/NX2Apple/build-queue.json"; } << 'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(1)
items = data if isinstance(data, list) else next((v for v in data.values() if isinstance(v, list)), [])
sys.exit(0 if any(e.get("status") in ("running", "queued") for e in items if isinstance(e, dict)) else 1)
PY
    then
        echo "local-build: the launcher is building a game, the build stays in $B/app and $APP is not replaced"
    else
        # Wait for the old launcher to be gone: `open` on a running instance only brings it forward with its old engine.
        # Never force it: a launcher that does not quit is busy (a build finishing, a copy to the iPhone, a question on screen),
        # so it is asked again every 2 minutes, for up to LOCAL_BUILD_QUIT_WAIT minutes (default 720), and the build waits.
        asked=0
        while :; do
            osascript -e 'tell application id "io.github.lumysia.nx2apple-online" to quit' 2> /dev/null || true
            for _ in $(seq 60); do pgrep -f "$APP/Contents/MacOS/" > /dev/null || break; sleep 0.5; done
            pgrep -f "$APP/Contents/MacOS/" > /dev/null || break
            if [ "$asked" -ge "${LOCAL_BUILD_QUIT_WAIT:-720}" ]; then
                echo "local-build: the launcher did not quit in ${LOCAL_BUILD_QUIT_WAIT:-720} min (busy?), the build stays in $B/app; install it with fork/local/local-build.sh --install-built"
                exit 0
            fi
            [ "$asked" = 0 ] && echo "local-build: the launcher is busy and did not quit, asking again every 2 min (the build waits in $B/app)"
            sleep 120; asked=$((asked + 2))
        done
        rm -rf "$APP.old"
        [ -d "$APP" ] && mv "$APP" "$APP.old"
        ditto "$B/app/NX2Apple.app" "$APP"
        rm -rf "$APP.old"
        installed=1
        args=$(grep -o "open -n .*" "$L/last-build.log" | tail -1 | sed 's/^.* --args //')
        eval "set -- $args"
        open -n "$APP" --args "$@"
        echo "local-build: engine $(grep -o 'engine_id [^ ]*' "$L/last-build.log" | tail -1)"
        echo "local-build: installed as $APP and opened"
        if [ -f "$B/app/build.json" ]; then
            python3 - "$B/app/build.json" "$APP/Contents/Resources/engine/.engine-id" "$L/installed.json" << 'PY'
import json, sys, time
record = json.load(open(sys.argv[1]))
try:
    record["engine"] = open(sys.argv[2]).read().strip()
except OSError:
    pass
record["installed"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
json.dump(record, open(sys.argv[3], "w"), indent=1)
PY
        fi
    fi
    # What was installed lives in /Applications; the staging copy goes.
    if [ -n "${installed:-}" ]; then rm -rf "$B/app"; fi
}
if [ -n "$INSTALL_ONLY" ]; then
    [ -d "$B/app/NX2Apple.app" ] || { echo "local-build: nothing built in $B/app" >&2; exit 1; }
    install_built
    exit 0
fi

if [ -z "$INSTALL_ONLY" ] && pgrep -f '\.app/Contents/MacOS/(dmhost|nxnative)( |$)' > /dev/null; then
    echo "local-build: a game is running, not building now" >&2
    exit 1
fi

cd "$ROOT"
grep -qx '/.local/' .git/info/exclude 2> /dev/null || echo '/.local/' >> .git/info/exclude
grep -qx '/local-build.sh' .git/info/exclude 2> /dev/null || echo '/local-build.sh' >> .git/info/exclude
if [ -z "$NO_PULL" ]; then
    fetched=""
    for _ in 1 2 3; do git fetch -q origin main && { fetched=1; break; }; sleep 10; done
    [ -n "$fetched" ] || { echo "local-build: could not fetch main from GitHub three times, nothing built" >&2; exit 1; }
    git checkout -q main || { echo "local-build: could not switch the checkout to main, nothing built" >&2; exit 1; }
    git merge -q --ff-only origin/main || { echo "local-build: main does not fast-forward here, nothing built" >&2; exit 1; }
fi
echo "local-build: $(git log --oneline -1)"

start=$SECONDS
GATE_DIR="$L/gate-lanes"

build_app() {
    rm -rf "$B/app.new"
    if ! tools/try-local --dir "$B/app.new" --no-open > "$L/last-build.log" 2>&1; then
        tail -15 "$L/last-build.log"
        echo "local-build: the app does not build, nothing installed (log: $L/last-build.log)" >&2
        return 1
    fi
    grep -a "^try-local: \(total\|engine_id\)" "$L/last-build.log" | cut -c1-120 || true
    # What this build is, next to the app (not inside it, which is signed): the install copies it to .local/installed.json,
    # where tools that put the app's iOS shell on a device read which build that shell came from.
    printf '{"commit": "%s", "subject": %s, "built": "%s"}\n' "$(git rev-parse HEAD)" \
        "$(git log -1 --format=%s | python3 -c 'import json, sys; print(json.dumps(sys.stdin.read().strip()))')" \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$B/app.new/build.json"
}

# The iOS shell project assembled from the built app's own Resources, as the launcher does it, must resolve its packages offline
# with every framework's device slice; the repo tree has folders the app may forget to carry.
gate_resources() {
    rm -rf "$B/gate-res"
    rsync -a --exclude engine --exclude python --exclude nxbuild "$B/app.new/NX2Apple.app/Contents/Resources/" "$B/gate-res/"
    if ! (cd frontend && NX2APPLE_GATE_RESOURCES="$B/gate-res" swift test --scratch-path "$B/gate-frontend" --filter ShellLocalPackagesTests) > "$B/gate-res.log" 2>&1 \
        || grep -q "testTheBuiltAppsResourcesResolve.*skipped" "$B/gate-res.log"; then
        grep -E "error|failed|skipped" "$B/gate-res.log" | head -10
        echo "local-build: gate: the app's iOS shell packages do not resolve, nothing installed (log: $B/gate-res.log)" >&2
        return 1
    fi
    rm -rf "$B/gate-res"
    echo "local-build: gate: the app's iOS shell packages resolve"
}

# A test bundle's own "Executed 0 tests" line (the other bundle, under --filter) means nothing: count the test cases.
gate_tests() {   # name, log, command...
    local name=$1 log=$2; shift 2
    local rc=0; "$@" > "$log" 2>&1 || rc=$?
    local passed failed
    passed=$(grep -ac "^Test Case .* passed" "$log" || true); failed=$(grep -ac "^Test Case .* failed" "$log" || true)
    if [ "$rc" != 0 ] || [ "$failed" != 0 ] || [ "$passed" = 0 ]; then
        grep -aE "error:|^Test Case .* failed|: error" "$log" | head -10
        echo "local-build: gate: $name tests failed ($passed passed, $failed failed, exit $rc), nothing installed (log: $log)" >&2
        exit 1
    fi
    echo "local-build: gate: $name tests: $passed passed"
}

gate_app() { build_app; gate_resources; }

gate_host() {
    if [ -z "$GATE_GAME" ]; then
        echo "local-build: gate: no game's Mac host has been built here yet (or set NXO_GATE_GAME), the host step is skipped"
        return 0
    fi
    if ! (cd engine/dm/host && make GAME="$GATE_GAME" "gen/$GATE_GAME/dmhost") > "$L/gate-host.log" 2>&1; then
        grep -E "error" "$L/gate-host.log" | head -10
        echo "local-build: gate: the Mac host does not build, nothing installed (log: $L/gate-host.log)" >&2
        return 1
    fi
}

gate_online() { gate_tests OnlineKit "$L/gate-online.log" bash -c 'cd online && swift test'; }

gate_nxonline() {
    if ! (cd frontend && swift build --build-tests --scratch-path "$B/gate-frontend") > "$L/gate-nxonline-build.log" 2>&1; then
        grep -aE "error:" "$L/gate-nxonline-build.log" | head -10
        echo "local-build: gate: the Mac launcher's tests do not build, nothing installed (log: $L/gate-nxonline-build.log)" >&2
        return 1
    fi
    gate_tests NXOnline "$L/gate-nxonline.log" \
        bash -c 'cd frontend && swift test --skip-build --scratch-path "$1" --filter NXOnlineTests' _ "$B/gate-frontend"
}

gate_ios() {
    if ! (cd frontend-ios && xcodebuild -scheme ShellHost -destination generic/platform=iOS -derivedDataPath "$B/gate-ios" build) > "$L/gate-ios.log" 2>&1; then
        grep -E "error:" "$L/gate-ios.log" | head -10
        echo "local-build: gate: the iOS shell does not build, nothing installed (log: $L/gate-ios.log)" >&2
        return 1
    fi
}

# The iPhone app's own code (frontend-ios/Shell/App) builds only with a game in it: an unsigned build with a clone of the
# last iOS game framework the launcher made, so a change there fails here and not on the phone.
gate_iphone() {
    local FW="$HOME/Library/Application Support/io.github.lumysia.nx2apple-online/shell/frameworks" game tools
    game=$(ls -d "$FW"/DmGame*.framework 2> /dev/null | head -1 || true)
    tools=$(ls -dt "$NX2APPLE_TRY_LOCAL_CACHE"/tools-*/res 2> /dev/null | head -1 || true)
    if [ -z "$game" ] || [ ! -x "$tools/tools/bin/xcodegen" ] || [ ! -x "$tools/python/bin/python3" ]; then
        echo "local-build: gate: no iOS game or bundled tools yet, the iPhone app's own code is not checked"
        return 0
    fi
    rm -rf "$L/gate-shell"; mkdir -p "$L/gate-shell/fw"
    cp -cR "$game" "$L/gate-shell/fw/"
    if ! (PATH="$tools/tools/bin:$PATH" FONT_PY="$tools/python/bin/python3" SHELL_DIR="$L/gate-shell/project" \
          DM_SHELL_FRAMEWORKS="$L/gate-shell/fw/$(basename "$game")" DM_ENGINE_DIR="$ROOT/engine" \
          DM_XCODE_DERIVED_DATA="$L/gate-shell-dd" frontend-ios/Shell/build_shell.sh --build) > "$L/gate-shell.log" 2>&1; then
        grep -E "error:|FAIL|RED" "$L/gate-shell.log" | head -10
        echo "local-build: gate: the iPhone app does not build, nothing installed (log: $L/gate-shell.log)" >&2
        return 1
    fi
    rm -rf "$L/gate-shell"
    echo "local-build: gate: the iPhone app builds"
}

gate_stop() {
    local pidfile
    for pidfile in "$GATE_DIR"/*.pid; do
        [ -e "$pidfile" ] && kill -TERM -- "-$(cat "$pidfile")" 2> /dev/null || true
    done
}

gate_fail() {
    ( set -C; echo "$1" > "$GATE_DIR/failed" ) 2> /dev/null || return 0
    local pidfile
    for pidfile in "$GATE_DIR"/*.pid; do
        [ "$pidfile" = "$GATE_DIR/$1.pid" ] || kill -TERM -- "-$(cat "$pidfile")" 2> /dev/null || true
    done
}

gate_lane() {   # name, function...
    local lane=$1; shift
    (
        trap 'lane_rc=$?; [ "$lane_rc" = 0 ] || gate_fail "$lane"; exit "$lane_rc"' EXIT
        lane_start=$SECONDS
        "$@"
        echo "local-build: gate: $lane ok ($((SECONDS - lane_start)) s)"
    ) &
    echo $! > "$GATE_DIR/$lane.pid"
}

# Gate: the Mac host, the Mac launcher's tests, the iOS shell and the app are lanes that run side by side, each compiling before it
# tests, and the first red one stops the rest. LOCAL_BUILD_SKIP_GATE=1 skips them (never for an install).
if [ -z "${LOCAL_BUILD_SKIP_GATE:-}" ]; then
    # The Mac host is built for one game this Mac has: NXO_GATE_GAME (.local/settings.sh), else the game whose host was
    # built last. A Mac that has built none skips the host step and says so.
    GATE_GAME=${NXO_GATE_GAME:-$(ls -t engine/dm/host/gen/*/dmhost 2> /dev/null | head -1 | xargs -n1 dirname 2> /dev/null | xargs -n1 basename 2> /dev/null)}
    echo "local-build: gate: Mac host for ${GATE_GAME:-no game yet}, the Mac launcher's tests, the iOS shell and the app, side by side"
    python3 tools/engine.py sync > "$L/gate-sync.log" 2>&1 || { tail -5 "$L/gate-sync.log"; echo "local-build: gate: engine sync failed" >&2; exit 1; }
    bash fork/packages.sh > "$L/gate-packages.log" 2>&1 || { tail -5 "$L/gate-packages.log"; echo "local-build: gate: Burrow or nxroomserver failed" >&2; exit 1; }
    rm -rf "$GATE_DIR"; mkdir -p "$GATE_DIR"
    trap 'gate_stop; exit 143' TERM INT HUP
    trap gate_stop EXIT
    set -m
    gate_lane app gate_app
    gate_lane nxonline gate_nxonline
    gate_lane iphone gate_iphone
    gate_lane ios gate_ios
    gate_lane online gate_online
    gate_lane host gate_host
    for pidfile in "$GATE_DIR"/*.pid; do wait "$(cat "$pidfile")" 2> /dev/null || true; done
    set +m
    if [ -e "$GATE_DIR/failed" ]; then
        rm -rf "$B/app.new" "$B/gate-res"
        echo "local-build: gate: the $(cat "$GATE_DIR/failed") lane failed, nothing installed" >&2
        exit 1
    fi
    trap - EXIT
    echo "local-build: gate: ok"
else
    build_app
fi
if [ -n "$GATE_ONLY" ]; then
    rm -rf "$B/app.new" "$L/tmp"
    echo "local-build: gate only, nothing installed ($(( (SECONDS - start) / 60 )) min $(( (SECONDS - start) % 60 )) s)"
    exit 0
fi
rm -rf "$B/app"
mv "$B/app.new" "$B/app"
# The gate's build output goes with the build; its derived data (gate-ios, gate-shell-dd) stays, so the next gate builds only what changed.
rm -rf "$B/app/work" "$B/gate-res"
if [ -n "$BUILD_ONLY" ]; then
    rm -rf "$L/tmp"
    echo "local-build: built in $(( (SECONDS - start) / 60 )) min $(( (SECONDS - start) % 60 )) s, waits in $B/app for --install-built"
    exit 0
fi
install_built
rm -rf "$L/tmp"
echo "local-build: done in $(( (SECONDS - start) / 60 )) min $(( (SECONDS - start) % 60 )) s: $B/app/NX2Apple.app"
du -sh "$L" "$CARGO_TARGET_DIR" "$ROOT/frontend/.build" "$ROOT/engine" 2> /dev/null || true; df -h / | tail -1
