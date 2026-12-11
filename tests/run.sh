#!/bin/sh
# Runs every check of this repository without Jenkins: the sh step check, then
# each tests/t_*.sh. A test that lacks a tool (docker, git, python3, an image)
# prints SKIP and exits 77; it counts as skipped, not passed.
# Usage: tests/run.sh [<pipeline dir>]   (default: this repository)
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=${1:-$(dirname "$here")}
pass=0
fail=0
skip=0
for t in "$here/check-sh-steps.sh" "$here"/t_*.sh; do
    [ -e "$t" ] || continue
    echo "-- ${t##*/}"
    sh "$t" "$root"
    rc=$?
    case $rc in
        0) pass=$((pass + 1)) ;;
        77) skip=$((skip + 1)) ;;
        *) fail=$((fail + 1)); echo "FAILED: ${t##*/} (rc $rc)" ;;
    esac
done
echo "tests: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
