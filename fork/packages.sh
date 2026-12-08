#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
packages="burrow nxroomserver"
checkout=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
for name in $packages; do
  read -r repo tag commit < <(python3 -c 'import json, sys; p = json.load(open("fork/fork.json"))[sys.argv[1]]; print(p["repo"], p["tag"], p["commit"])' "$name")
  if [ "$(git -C "$name" rev-parse HEAD 2>/dev/null || true)" != "$commit" ]; then
    [ -d "$name/.git" ] || git init -q "$name"
    source="https://github.com/$repo.git"
    if [ "$checkout" != "$PWD" ] && [ "$(git -C "$checkout/$name" rev-parse -q --verify "refs/tags/$tag^{commit}" 2>/dev/null || true)" = "$commit" ]; then
      source="$checkout/$name"
    fi
    git -C "$name" fetch -q --depth 1 "$source" "refs/tags/$tag:refs/tags/$tag"
    got=$(git -C "$name" rev-parse "refs/tags/$tag^{commit}")
    if [ "$got" != "$commit" ]; then
      echo "$name: $tag is $got, fork/fork.json pins $commit" >&2
      exit 1
    fi
    git -C "$name" -c advice.detachedHead=false checkout -q --force "$commit"
  fi
done
[ "${1:-}" = --fetch-only ] && exit 0
for name in $packages; do
  "$name/apple.sh"
done
