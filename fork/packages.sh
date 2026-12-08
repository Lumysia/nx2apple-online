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
for name in $packages; do
  "$name/apple.sh"
done
