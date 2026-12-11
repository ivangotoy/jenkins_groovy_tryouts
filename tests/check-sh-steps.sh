#!/bin/sh
# Syntax-checks every `sh` step of the pipelines (and of vars/) without
# Jenkins: each step is extracted with the Groovy string escapes applied, then
# checked with `sh -n` and, when installed, `shellcheck -s sh -S warning`.
# Usage: tests/check-sh-steps.sh [<pipeline dir>]   (default: this repository)
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
out=$(mktemp -d "${TMPDIR:-/tmp}/sh-steps.XXXXXX") || exit 1
trap 'rm -rf "$out"' EXIT

set --
for f in "$root"/pipeline_*.groovy "$root"/vars/*.groovy; do
    [ -e "$f" ] && set -- "$@" "$f"
done
if [ $# -eq 0 ]; then
    echo "FAIL: no pipeline files in $root"
    exit 1
fi
python3 -I "$here/extract_sh_steps.py" dump "$out" "$@" > "$out/list" || {
    echo "FAIL: extract_sh_steps.py dump"
    exit 1
}

if command -v shellcheck >/dev/null 2>&1; then
    lint=1
else
    lint=0
    echo "shellcheck not installed: only sh -n"
fi
n=0
fail=0
while IFS= read -r step; do
    n=$((n + 1))
    sh -n "$step" || { echo "FAIL: sh -n ${step##*/}"; fail=1; }
    if [ "$lint" -eq 1 ]; then
        shellcheck -s sh -S warning "$step" || { echo "FAIL: shellcheck ${step##*/}"; fail=1; }
    fi
done < "$out/list"
if [ "$n" -eq 0 ]; then
    echo "FAIL: no sh steps found"
    fail=1
fi
echo "sh steps checked: $n in $# files"
[ "$fail" -eq 0 ] && echo PASS
exit "$fail"
