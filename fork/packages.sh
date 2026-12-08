#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
packages="burrow nxroomserver"
checkout=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")

pinned() {
  [ "$(git -C "$1" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null || true)" = "$commit" ]
}

fetch_tag() {
  [ -d "$1/.git" ] || git init -q "$1"
  for pause in 5 15 30 end; do
    git -C "$1" fetch -q --depth 1 "$2" "refs/tags/$tag:refs/tags/$tag" && return 0
    [ "$pause" = end ] && return 1
    echo "$name: fetching $tag from $2 failed, again in $pause s" >&2
    sleep "$pause"
  done
}

for name in $packages; do
  read -r repo tag commit < <(python3 -c 'import json, sys; p = json.load(open("fork/fork.json"))[sys.argv[1]]; print(p["repo"], p["tag"], p["commit"])' "$name")
  if [ "$(git -C "$name" rev-parse HEAD 2>/dev/null || true)" != "$commit" ]; then
    github="https://github.com/$repo.git"
    if [ "$checkout" != "$PWD" ]; then
      pinned "$checkout/$name" || fetch_tag "$checkout/$name" "$github"
      fetch_tag "$name" "$checkout/$name"
    else
      fetch_tag "$name" "$github"
    fi
    if ! pinned "$name"; then
      echo "$name: $tag is $(git -C "$name" rev-parse "refs/tags/$tag^{commit}"), fork/fork.json pins $commit" >&2
      exit 1
    fi
    git -C "$name" -c advice.detachedHead=false checkout -q --force "$commit"
  fi
done
[ "${1:-}" = --fetch-only ] && exit 0

# What a package builds, and the stamp that says from which commit and for which platforms. A package whose stamp matches is
# not built again (each build is several fat-LTO cargo runs); a worktree takes the main checkout's build when that one matches.
# APPLE_PLATFORMS (e.g. "macos ios") asks the package scripts for fewer slices; empty means all of them.
outputs() {
  case "$1" in
    burrow) echo "apple/BurrowFFI.xcframework apple/Sources/BurrowKit/burrow.swift" ;;
    nxroomserver) echo "RoomServerKit/RoomServerFFI.xcframework" ;;
  esac
}
stamp_of() { echo "$(git -C "$1" rev-parse HEAD) ${APPLE_PLATFORMS:-all}"; }
built() {
  local have; have=$(cat "$1/.apple-built" 2>/dev/null || true)
  [ "$have" = "$2" ] || [ "$have" = "${2%% *} all" ] || return 1
  for out in $(outputs "$3"); do [ -e "$1/$out" ] || return 1; done
}

for name in $packages; do
  want=$(stamp_of "$name")
  if built "$name" "$want" "$name"; then
    echo "$name: already built from $want"
    continue
  fi
  if [ "$checkout" != "$PWD" ] && built "$checkout/$name" "$want" "$name"; then
    for out in $(outputs "$name"); do
      rm -rf "${name:?}/$out"
      mkdir -p "$(dirname "$name/$out")"
      cp -cR "$checkout/$name/$out" "$name/$out" 2>/dev/null || cp -R "$checkout/$name/$out" "$name/$out"
    done
    echo "$want" > "$name/.apple-built"
    echo "$name: taken from the main checkout's build of $want"
    continue
  fi
  rm -f "$name/.apple-built"
  APPLE_PLATFORMS="${APPLE_PLATFORMS:-}" "$name/apple.sh"
  echo "$want" > "$name/.apple-built"
done
