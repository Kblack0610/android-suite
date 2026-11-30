#!/usr/bin/env bash
# The shell lint CI runs (.github/workflows/ci.yml) and .githooks/pre-push runs before a push, so the
# two cannot drift. With no arguments it reads every tracked *.sh; the hook passes the changed ones,
# as paths from the repo root. Plain bash 3.2 (macOS) runs it: no mapfile.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
files=()
if [ "$#" -eq 0 ]; then
    while IFS= read -r -d '' f; do files+=("$f"); done < <(git ls-files -z '*.sh')
else
    files=("$@")
fi
[ "${#files[@]}" -gt 0 ] || exit 0
rc=0
for f in "${files[@]}"; do bash -n "$f" || rc=1; done
# Error severity: the tree is clean there; six older warnings would red every PR at warning.
shellcheck -S error "${files[@]}" || rc=1
exit "$rc"
