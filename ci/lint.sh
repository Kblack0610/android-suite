#!/usr/bin/env bash
# The shell lint CI runs (.github/workflows/ci.yml) and .githooks/pre-push runs before a push, so the
# two cannot drift. With no arguments it reads every tracked *.sh; the hook passes the changed ones.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
if [ "$#" -eq 0 ]; then
    mapfile -d '' files < <(git ls-files -z '*.sh')
else
    files=("$@")
fi
[ "${#files[@]}" -gt 0 ] || exit 0
for f in "${files[@]}"; do bash -n "$f"; done
# Error severity: the tree is clean there; six older warnings would red every PR at warning.
shellcheck -S error "${files[@]}"
